import unittest

from cctp_attester import (
    DOMAINS,
    MESSAGE_SENT,
    Endpoint,
    attestations,
    relay_page,
    signed_message,
)


class TestAttester(unittest.TestCase):
    def setUp(self):
        self.source = Endpoint("https://example.invalid", "0x" + "11" * 20, "0x" + "22" * 20)
        self.destination = Endpoint("https://example.invalid", "0x" + "33" * 20, "0x" + "44" * 20)
        self.tx = "0x" + "ab" * 32
        self.header = "0x" + "cd" * 32
        self.endpoints = {0: self.source, 6: self.destination}
        self.message = bytearray(376)
        self.message[3] = 1
        self.message[11] = 6
        self.message[56:76] = bytes.fromhex("11" * 20)
        self.message[88:108] = bytes.fromhex("33" * 20)
        self.message[140:144] = (2000).to_bytes(4, "big")
        self.message[151] = 1
        self.message[164:184] = bytes.fromhex(DOMAINS[0][1][2:])
        self.message[196:216] = bytes.fromhex("55" * 20)
        self.message[247] = 1
        self.message[260:280] = bytes.fromhex("66" * 20)
        self.signed = []

    def sign(self, message):
        self.signed.append(message)
        return "0x" + "77" * 65

    def receipt(self):
        body = (32).to_bytes(32, "big") + len(self.message).to_bytes(32, "big") + self.message + bytes(8)
        return {
            "transactionHash": self.tx,
            "blockHash": self.header,
            "blockNumber": "0x10",
            "status": "0x1",
            "logs": [{"address": self.source.transmitter, "topics": [MESSAGE_SENT], "data": "0x" + body.hex(), "logIndex": "0x7"}],
        }

    def request(self, *, finalized="0x11", canonical=None, chain="0xaa36a7"):
        def rpc(_, method, *params):
            if method == "eth_chainId":
                return chain
            if method == "eth_getTransactionReceipt":
                return self.receipt()
            if method == "eth_getBlockByNumber":
                if params[0] == "finalized":
                    return {"number": finalized}
                return {"hash": canonical or self.header}
            raise AssertionError(method)
        return attestations(0, self.tx, self.endpoints, rpc, self.sign)

    def test_attests_only_a_finalized_message_to_the_configured_messenger(self):
        messages = self.request()
        self.assertEqual(len(messages), 1)
        self.assertEqual(messages[0]["status"], "complete")
        self.assertEqual(messages, self.request())
        signed = bytes.fromhex(messages[0]["message"][2:])
        self.assertNotEqual(signed[12:44], b"\x00" * 32)
        self.assertEqual(signed[144:148], (2000).to_bytes(4, "big"))
        self.assertEqual(signed[148:], self.message[148:])

    def test_validates_the_route_and_canonical_block_before_signing(self):
        self.assertEqual(self.request(finalized="0xf"), [])
        self.assertEqual(self.request(canonical="0x" + "ee" * 32), [])
        self.message[107] ^= 1
        self.assertIsNone(signed_message(self.message, 0, self.tx, 7, self.endpoints))
        self.assertEqual(self.request(), [])
        self.assertEqual(self.signed, [])
        with self.assertRaises(ValueError):
            self.request(chain="0x1")

    def test_relay_skips_delivered_nonces_and_submits_a_finalized_message_once(self):
        delivered = set()
        submissions = []

        def rpc(_, method, *params):
            if method == "eth_getLogs":
                return [{"transactionHash": self.tx}] * 2
            if method == "eth_chainId":
                return "0xaa36a7"
            if method == "eth_getTransactionReceipt":
                return self.receipt()
            if params[0] == "finalized":
                return {"number": "0x11"}
            return {"hash": self.header}

        def send(destination, message):
            self.assertEqual(destination, self.destination)
            submissions.append(message)
            delivered.add(message["eventNonce"])

        for _ in range(2):
            relay_page(0, 16, 17, self.endpoints, rpc, self.sign, send,
                       lambda _, nonce: nonce in delivered)
        self.assertEqual(len(submissions), 1)
        self.assertEqual(len(self.signed), 1)


if __name__ == "__main__":
    unittest.main()
