// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.13;

import {BaseAccessManagerDeployment} from "../../base-chain/BaseAccessManagerDeployment.sol";
import {BaseChain} from "../../base-chain/BaseChain.sol";

/// @notice Creation code for a strategy's Base manager and 3F policy.
/// @dev Called through a permissionless CREATE2 deployer. Installs no runtime code.
contract BaseThreeFMakerInit {
    error InvalidConfiguration();

    constructor(address ethereumAccount) {
        address admin = BaseChain.l2Alias(ethereumAccount);
        if (
            block.chainid != BaseChain.BASE_CHAIN_ID || ethereumAccount == address(0) || admin.code.length > 0
                || BaseChain.THREE_F_REQUESTS_FACTORY.code.length == 0 || BaseChain.THREE_F_FACILITY.code.length == 0
        ) revert InvalidConfiguration();

        BaseChain.createThreeFPolicy(BaseAccessManagerDeployment.getOrCreate(ethereumAccount));

        assembly ("memory-safe") {
            return(0, 0)
        }
    }
}
