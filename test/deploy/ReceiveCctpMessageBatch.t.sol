// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {IMulticall3} from "forge-std/interfaces/IMulticall3.sol";

import {ReceiveCctpMessageBaseScript} from "script/actions/base-chain/base/ReceiveCctpMessageBase.s.sol";
import {BaseChain} from "script/base-chain/BaseChain.sol";
import {IMessageTransmitterV2} from "script/utils/interfaces/ICCTPv2.sol";

contract ReceiveCctpMessageBatchTest is Test, ReceiveCctpMessageBaseScript {
    address public destination;
    bytes public calldataSent;

    function sendTransaction(address target, bytes memory data) public override {
        destination = target;
        calldataSent = data;
    }

    function testBatchEncodesOneDestinationTransaction() public {
        bytes[] memory messages = new bytes[](2);
        messages[0] = hex"01";
        messages[1] = hex"02";
        bytes[] memory attestations = new bytes[](2);
        attestations[0] = hex"03";
        attestations[1] = hex"04";

        this.runBatch(messages, attestations);

        IMulticall3.Call3[] memory calls = new IMulticall3.Call3[](2);
        for (uint256 i; i < calls.length; ++i) {
            calls[i] = IMulticall3.Call3({
                target: BaseChain.MESSAGE_TRANSMITTER,
                allowFailure: false,
                callData: abi.encodeCall(IMessageTransmitterV2.receiveMessage, (messages[i], attestations[i]))
            });
        }

        assertEq(destination, BaseChain.MULTICALL3);
        assertEq(calldataSent, abi.encodeCall(IMulticall3.aggregate3, (calls)));
    }

    function testRejectsMismatchedMessagesAndAttestations() public {
        bytes[] memory messages = new bytes[](1);
        bytes[] memory attestations = new bytes[](0);
        vm.expectRevert(ReceiveCctpMessageBaseScript.InvalidBatchLength.selector);
        this.runBatch(messages, attestations);
    }
}
