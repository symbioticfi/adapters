"""Serve Circle-style attestations for finalized burns on the paired mock testnets."""

import argparse
import hashlib
import json
import logging
import re
import subprocess
import time
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen


DOMAINS = {
    0: (11155111, "0x809e6c18bc13cc7c9f7b8000d74243baacce84d7"),
    6: (84532, "0x4ebd6c79ce7927156f5e1ed972d55ccaa3a66ac3"),
}
MESSAGE_SENT = "0x8c5261668696ce22758910d05bab8f186d6eb247ceac2af2e82c7dc17669b036"
OFFICIAL_TESTNET = {
    "0x8fe6b999dc680ccfdd5bf7eb0974218be2542daa",
    "0xe737e5cebeeba77efe34d4aa090756590b1ce275",
}
FINALIZED = (2000).to_bytes(4, "big")


@dataclass(frozen=True)
class Endpoint:
    rpc: str
    messenger: str
    transmitter: str
    start_block: int = 0


def address_word(address):
    if not re.fullmatch(r"0x[0-9a-fA-F]{40}", address) or not int(address, 16):
        raise ValueError("invalid nonzero contract address")
    return bytes(12) + bytes.fromhex(address[2:])


def signed_message(raw, source, tx_hash, log_index, endpoints):
    destination = 6 if source == 0 else 0
    if (
        len(raw) != 376
        or raw[:12] != b"".join(n.to_bytes(4, "big") for n in (1, source, destination))
        or any(raw[12:44])
        or raw[44:76] != address_word(endpoints[source].messenger)
        or raw[76:108] != address_word(endpoints[destination].messenger)
        or any(raw[108:140])
        or raw[140:144] != FINALIZED
        or any(raw[144:148])
        or raw[148:152] != b"\0\0\0\1"
        or raw[152:184] != address_word(DOMAINS[source][1])
        or not any(raw[216:248])
        or any(raw[280:376])
    ):
        return None
    nonce = hashlib.sha256(bytes.fromhex(tx_hash[2:]) + log_index.to_bytes(32, "big")).digest()
    return bytes(raw[:12]) + nonce + bytes(raw[44:144]) + FINALIZED + bytes(raw[148:])


def attestations(source, tx_hash, endpoints, rpc, sign):
    endpoint = endpoints[source]
    if int(rpc(endpoint.rpc, "eth_chainId"), 16) != DOMAINS[source][0]:
        raise ValueError("RPC does not match the configured testnet")
    receipt = rpc(endpoint.rpc, "eth_getTransactionReceipt", tx_hash)
    if not receipt or receipt["status"] != "0x1" or receipt["transactionHash"].lower() != tx_hash:
        return []
    finalized = rpc(endpoint.rpc, "eth_getBlockByNumber", "finalized", False)
    if int(receipt["blockNumber"], 16) > int(finalized["number"], 16):
        return []
    canonical = rpc(endpoint.rpc, "eth_getBlockByNumber", receipt["blockNumber"], False)
    if not canonical or canonical["hash"] != receipt["blockHash"]:
        return []

    result = []
    for log in receipt["logs"]:
        if log["address"].lower() != endpoint.transmitter.lower() or log["topics"] != [MESSAGE_SENT]:
            continue
        data = bytes.fromhex(log["data"][2:])
        if len(data) != 64 + 384 or int.from_bytes(data[:32]) != 32 or int.from_bytes(data[32:64]) != 376:
            continue
        message = signed_message(data[64:440], source, tx_hash, int(log["logIndex"], 16), endpoints)
        if message is None:
            continue
        result.append({
            "cctpVersion": 2,
            "eventNonce": "0x" + message[12:44].hex(),
            "message": "0x" + message.hex(),
            "attestation": sign(message),
            "status": "complete",
        })
    return result


def json_rpc(url, method, *parameters):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": parameters}).encode()
    request = Request(url, data=body, headers={"Content-Type": "application/json"})
    with urlopen(request, timeout=10) as response:
        payload = json.load(response)
    if "error" in payload:
        raise ValueError(f"{method} failed")
    return payload["result"]


def wallet_args(account, password_file, keystore=None):
    return (["--keystore", keystore] if keystore else ["--account", account]) + ["--password-file", password_file]


def make_signer(account, password_file, keystore=None):
    def sign(message):
        digest = subprocess.run(["cast", "keccak", "0x" + message.hex()], check=True, capture_output=True, text=True).stdout.strip()
        args = ["cast", "wallet", "sign", "--no-hash", *wallet_args(account, password_file, keystore), digest]
        signature = subprocess.run(args, check=True, capture_output=True, text=True, timeout=15).stdout.strip()
        if not re.fullmatch(r"0x[0-9a-fA-F]{130}", signature):
            raise ValueError("invalid attestation signature")
        return signature
    return sign


def relay_page(source, first, last, endpoints, rpc, sign, send, used):
    origin = endpoints[source]
    remote = endpoints[6 if source == 0 else 0]
    logs = rpc(origin.rpc, "eth_getLogs", {
        "address": origin.transmitter,
        "topics": [MESSAGE_SENT],
        "fromBlock": hex(first),
        "toBlock": hex(last),
    })
    transactions = dict.fromkeys(log["transactionHash"].lower() for log in logs)
    for tx_hash in transactions:
        # Skip signing messages that have already been delivered. A restarted
        # relay can replay any finalized page without submitting a duplicate.
        def attest(message):
            nonce = "0x" + message[12:44].hex()
            return "" if used(remote, nonce) else sign(message)

        for message in attestations(source, tx_hash, endpoints, rpc, attest):
            if message["attestation"]:
                send(remote, message)


def run_relay(endpoints, sign, signer, state_path):
    cursor = {str(domain): endpoint.start_block for domain, endpoint in endpoints.items()}
    if state_path.exists():
        saved = json.loads(state_path.read_text())
        if saved["transmitters"] != {str(d): p.transmitter for d, p in endpoints.items()}:
            raise ValueError("relay cursor belongs to a different route")
        cursor = saved["cursor"]

    def used(endpoint, nonce):
        raw = subprocess.run(
            ["cast", "call", "--rpc-url", endpoint.rpc, endpoint.transmitter,
             "usedNonces(bytes32)(uint256)", nonce],
            check=True, capture_output=True, text=True, timeout=20,
        ).stdout.strip()
        return int(raw.split()[0], 10) != 0

    def send(endpoint, message):
        try:
            result = subprocess.run(
                ["cast", "send", "--rpc-url", endpoint.rpc, *signer, "--gas-limit", "500000", "--json",
                 endpoint.transmitter, "receiveMessage(bytes,bytes)", message["message"], message["attestation"]],
                check=True, capture_output=True, text=True, timeout=120,
            )
            receipt = json.loads(result.stdout)
            receipt = receipt.get("data", receipt)
            if receipt["status"] != "0x1":
                raise ValueError("receiveMessage reverted")
            logging.info("Delivered %s in %s", message["eventNonce"], receipt["transactionHash"])
        except (KeyError, OSError, ValueError, subprocess.SubprocessError):
            if not used(endpoint, message["eventNonce"]):
                raise

    while True:
        progressed = False
        for domain, endpoint in endpoints.items():
            try:
                start = cursor[str(domain)]
                head = json_rpc(endpoint.rpc, "eth_getBlockByNumber", "finalized", False)
                last = min(start + 1999, int(head["number"], 16))
                if last < start:
                    continue
                relay_page(domain, start, last, endpoints, json_rpc, sign, send, used)
                candidate = {**cursor, str(domain): last + 1}
                temporary = state_path.with_suffix(".tmp")
                temporary.write_text(json.dumps({
                    "transmitters": {str(d): p.transmitter for d, p in endpoints.items()},
                    "cursor": candidate,
                }) + "\n")
                temporary.replace(state_path)
                cursor = candidate
                progressed = True
            except (KeyError, OSError, ValueError, subprocess.SubprocessError) as exc:
                # RPC response and command arguments can contain credentials.
                logging.warning("CCTP relay domain %s will retry (%s)", domain, type(exc).__name__)
        if not progressed:
            time.sleep(12)


def serve(endpoints, sign, bind, port):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path == "/healthz":
                self.send_response(200)
                self.end_headers()
                return
            uri = urlsplit(self.path)
            match = re.fullmatch(r"/v2/messages/(0|6)", uri.path)
            txs = parse_qs(uri.query).get("transactionHash", [])
            if not match or len(txs) != 1 or not re.fullmatch(r"0x[0-9a-fA-F]{64}", txs[0]):
                self.send_error(400, "Expected a testnet domain and transaction hash")
                return
            try:
                messages = attestations(int(match[1]), txs[0].lower(), endpoints, json_rpc, sign)
            except (KeyError, OSError, ValueError, subprocess.SubprocessError):
                self.send_error(502, "Testnet RPC or attestation signer unavailable")
                return
            if not messages:
                self.send_error(404, "No finalized mock CCTP message")
                return
            payload = json.dumps({"messages": messages}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

    return ThreadingHTTPServer((bind, port), Handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", required=True, type=Path)
    parser.add_argument("--account", default="testnet-deployer")
    parser.add_argument("--password-file", required=True)
    parser.add_argument("--keystore", help="Path to the testnet deployer keystore mounted by the host")
    parser.add_argument("--relay", action="store_true", help="Submit both directions after source finality")
    parser.add_argument("--state", type=Path, default=Path("cctp-relay-state.json"))
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--port", default=8079, type=int)
    args = parser.parse_args()
    config = json.loads(args.config.read_text())
    endpoints = {
        domain: Endpoint(route["rpc"], route["messenger"], route["transmitter"], route["startBlock"])
        for domain, route in ((0, config["sepolia"]), (6, config["baseSepolia"]))
    }
    for domain, endpoint in endpoints.items():
        for address in (endpoint.messenger, endpoint.transmitter):
            address_word(address)
            if address.lower() in OFFICIAL_TESTNET:
                parser.error("configure the locally deployed mock CCTP contracts")
        if int(json_rpc(endpoint.rpc, "eth_chainId"), 16) != DOMAINS[domain][0]:
            parser.error(f"RPC for domain {domain} is on the wrong testnet")
    signer = wallet_args(args.account, args.password_file, args.keystore)
    try:
        actual = subprocess.run(["cast", "wallet", "address", *signer], check=True, capture_output=True, text=True, timeout=15).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        parser.error("could not open the configured testnet deployer")
    if actual.lower() != config["attester"].lower():
        parser.error("signer does not match the testnet attester address")
    sign = make_signer(args.account, args.password_file, args.keystore)
    server = serve(endpoints, sign, args.bind, args.port)
    if args.relay:
        logging.basicConfig(level=logging.INFO)
        # An HTTP caller and the worker use the same attestation format.
        from threading import Thread
        Thread(target=server.serve_forever, daemon=True).start()
        run_relay(endpoints, sign, signer, args.state)
    else:
        server.serve_forever()


if __name__ == "__main__":
    main()
