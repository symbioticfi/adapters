// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity ^0.8.28;

import {AaveV3Liquidity} from "src/contracts/merkle-adapter/automations/liquidity/AaveV3Liquidity.sol";
import {AaveV4Liquidity} from "src/contracts/merkle-adapter/automations/liquidity/AaveV4Liquidity.sol";
import {EulerLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/EulerLiquidity.sol";
import {LidoLendLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/LidoLendLiquidity.sol";
import {MorphoLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/MorphoLiquidity.sol";

import {Script} from "forge-std/Script.sol";

/// @notice Deploys the stateless withdrawal liquidity readers.
contract DeployLiquidityReaders is Script {
    function run() external returns (address aaveV3, address aaveV4, address morpho, address euler, address lidoLend) {
        vm.startBroadcast();
        aaveV3 = address(new AaveV3Liquidity());
        aaveV4 = address(new AaveV4Liquidity());
        morpho = address(new MorphoLiquidity());
        euler = address(new EulerLiquidity());
        lidoLend = address(new LidoLendLiquidity());
        vm.stopBroadcast();
    }
}
