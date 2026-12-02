# Sepolia mock CCTP

Sepolia and Base Sepolia use the official Circle V2 TokenMessenger and
MessageTransmitter bytecode with a small settlement reserve on each chain.
The token pair is the 3F six-decimal test USDC listed in the 3F deployment
registry. On deposit, the messenger moves tokens into its local reserve.
An attested delivery releases the paired settlement token from the
destination reserve. Fund each reserve for the maximum balance that can
arrive from the other chain.

## Deploy and connect the pair

1. Run `python3 script/deploy/testnet/upstream/prepare.py cctp-v2`.
2. Set `CCTP_TESTNET_OWNER` and `CCTP_TESTNET_ATTESTER` to the testnet deployer
   address. For each RPC, run the deployment script with the Foundry
   `testnet-deployer` account. Add `--broadcast` to deploy.
3. On each messenger, call `addRemoteTokenMessenger(uint32,bytes32)` with the
   other domain and its messenger address padded to 32 bytes. Ethereum Sepolia
   is domain `0`. Base Sepolia is domain `6`.
4. Fund the Ethereum reserve with `0x809e6c18bc13cc7c9f7b8000d74243baacce84d7`
   and the Base reserve with `0x4ebd6c79ce7927156f5e1ed972d55ccaa3a66ac3`.
   Use the reserve addresses returned by the deployment script.

```bash
forge script script/deploy/testnet/DeploySepoliaCctp.s.sol:SepoliaCctpScript \
  --rpc-url "$TESTNET_RPC_URL" --account testnet-deployer \
  --password-file "$TESTNET_PASSWORD_FILE"
```

## Relay finalized deposits

Use the deployed endpoints in `script/deploy/testnet/cctp-deployments.json`.
The relay signs finalized, zero-fee messages from the configured mock messengers
and submits the destination receipt on both routes. The testnet deployer needs gas
on both chains. The test solver can use the same service as its Circle-style
`attestationUrl` on port 8079.

```bash
python3 script/deploy/testnet/upstream/cctp_attester.py \
  --config script/deploy/testnet/cctp-deployments.json --password-file "$TESTNET_PASSWORD_FILE" \
  --relay --state /tmp/sepolia-cctp-relay-state.json
```

Run `forge test --match-path test/deploy/SepoliaCctp.t.sol` to exercise both
directions, the Circle events, invalid signatures, and replay protection.
