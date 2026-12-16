// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {LidoLendLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/LidoLendLiquidity.sol";

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

/// @notice Deploys the Lido Lend supply withdrawal liquidity reader.
contract DeployLidoLendLiquidity is Script {
    function run() external returns (address helper) {
        vm.startBroadcast();
        helper = address(new LidoLendLiquidity());
        vm.stopBroadcast();
        console2.log("LidoLendLiquidity", helper);
    }
}
