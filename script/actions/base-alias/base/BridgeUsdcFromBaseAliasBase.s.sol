// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {BaseAliasActionBase} from "./BaseAliasActionBase.s.sol";
import {BaseAliasPayloads} from "../../../base-chain/BaseAliasPayloads.sol";

import {IMerkleAccount} from "src/interfaces/merkle-adapter/IMerkleAccount.sol";

import {Logs} from "../../../utils/Logs.sol";

/// @title BridgeUsdcFromBaseAliasBase
/// @notice Base script queuing the manager's approval, CCTP burn and allowance reset.
contract BridgeUsdcFromBaseAliasBaseScript is BaseAliasActionBase {
    /**
     * @notice Queues the AccessManager approval, burn and approval reset in order.
     * @dev Uses the `approveBaseBridge` and `bridgeToEthereum` leaves.
     * After Circle attests the burn (source domain 6), relay it on Ethereum with `ReceiveCctpMessage`.
     */
    function runBase(string memory manifest, string memory proofs, uint256 amount)
        public
        virtual
        returns (bytes memory data)
    {
        BaseAliasPayloads.Deployment memory deployment = _deployment(manifest);
        IMerkleAccount.Action[] memory actions = new IMerkleAccount.Action[](3);
        actions[0] = BaseAliasPayloads.approveBaseBridge(deployment, amount);
        actions[1] = BaseAliasPayloads.bridgeToEthereum(deployment, amount);
        actions[2] = BaseAliasPayloads.approveBaseBridge(deployment, 0);
        data = _manage(deployment, proofs, actions);
        Logs.log(
            string.concat(
                "Bridge USDC from the Base manager to Ethereum\n    account:",
                vm.toString(deployment.ethereumAccount),
                "\n    amount:",
                vm.toString(amount)
            )
        );
    }
}
