// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.13;

import {BaseAccessManagerDeployment} from "../../base-chain/BaseAccessManagerDeployment.sol";
import {BaseChain} from "../../base-chain/BaseChain.sol";
import {ThreeFPolicy} from "../../../src/contracts/merkle-adapter/capabilities/policies/ThreeFPolicy.sol";

import {MigratablesFactory} from "@symbioticfi/core/src/contracts/common/MigratablesFactory.sol";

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

        address manager = BaseAccessManagerDeployment.getOrCreate(ethereumAccount);
        address factory = address(new MigratablesFactory(address(this)));
        MigratablesFactory(factory)
            .whitelist(
                address(new ThreeFPolicy(factory, BaseChain.THREE_F_REQUESTS_FACTORY, BaseChain.THREE_F_FACILITY))
            );
        MigratablesFactory(factory).create(1, manager, abi.encode(manager));
        MigratablesFactory(factory).transferOwnership(manager);

        assembly ("memory-safe") {
            return(0, 0)
        }
    }
}
