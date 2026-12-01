// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";

import {BaseChain} from "../../../base-chain/BaseChain.sol";

import {IMessageTransmitterV2} from "../../../utils/interfaces/ICCTPv2.sol";

import {Logs} from "../../../utils/Logs.sol";
import {ScriptBase} from "../../../utils/ScriptBase.s.sol";

/// @title ReceiveCctpMessageBase
/// @notice Base script relaying an attested CCTP v2 message on Ethereum or Base.
contract ReceiveCctpMessageBaseScript is ScriptBase {
    /// @notice The batch is empty or the input arrays have different lengths.
    error InvalidBatchLength();

    /// @notice Receives several already-attested CCTP messages in one destination transaction.
    /// @dev Every message must be deliverable on this chain. A failed receive reverts the batch.
    function runBatch(bytes[] calldata messages, bytes[] calldata attestations) public returns (bytes memory data) {
        if (messages.length == 0 || messages.length != attestations.length) revert InvalidBatchLength();

        IMulticall3.Call3[] memory calls = new IMulticall3.Call3[](messages.length);
        for (uint256 i; i < messages.length; ++i) {
            calls[i] = IMulticall3.Call3({
                target: BaseChain.MESSAGE_TRANSMITTER,
                allowFailure: false,
                callData: abi.encodeCall(IMessageTransmitterV2.receiveMessage, (messages[i], attestations[i]))
            });
        }
        data = abi.encodeCall(IMulticall3.aggregate3, (calls));
        sendTransaction(BaseChain.MULTICALL3, data);
        Logs.log(string.concat("Receive CCTP messages\n    chainId:", vm.toString(block.chainid)));
        Logs.logSimulationLink(BaseChain.MULTICALL3, data);
    }

    /**
     * @notice Calls `receiveMessage` on the local MessageTransmitter, minting USDC to the message's recipient.
     * @dev Anyone can relay, because the bridge leaves set no destination caller. Fetch `message` and `attestation`
     * from Circle's API, `GET https://iris-api.circle.com/v2/messages/<sourceDomain>?transactionHash=<burnTx>`,
     * once its status is `complete`. Run on the destination chain.
     */
    function runBase(bytes memory message, bytes memory attestation) public virtual returns (bytes memory data) {
        data = abi.encodeCall(IMessageTransmitterV2.receiveMessage, (message, attestation));
        sendTransaction(BaseChain.MESSAGE_TRANSMITTER, data);
        Logs.log(string.concat("Receive CCTP message\n    chainId:", vm.toString(block.chainid)));
        Logs.logSimulationLink(BaseChain.MESSAGE_TRANSMITTER, data);
    }
}
