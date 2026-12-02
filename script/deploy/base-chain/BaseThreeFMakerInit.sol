// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.13;

import {BaseAccessManagerDeployment} from "../../base-chain/BaseAccessManagerDeployment.sol";
import {BaseChain} from "../../base-chain/BaseChain.sol";

/// @notice Creation code for a strategy's Base manager and 3F policy.
/// @dev Called through a permissionless CREATE2 deployer. Installs no runtime code.
contract BaseThreeFMakerInit {
    error InvalidConfiguration();

    constructor(address ethereumAccount) {
        BaseChain.ThreeFDeployment memory deployment = BaseChain.threeFDeployment();
        if (
            ethereumAccount == address(0) || BaseChain.l2Alias(ethereumAccount).code.length > 0
                || deployment.requestsFactory.code.length == 0 || deployment.facility.code.length == 0
        ) revert InvalidConfiguration();

        BaseChain.createThreeFPolicy(deployment, BaseAccessManagerDeployment.getOrCreate(ethereumAccount));

        assembly ("memory-safe") {
            return(0, 0)
        }
    }
}
