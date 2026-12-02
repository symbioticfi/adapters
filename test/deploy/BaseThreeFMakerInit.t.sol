// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {BaseChain} from "script/base-chain/BaseChain.sol";
import {BaseThreeFMakerInit} from "script/deploy/base-chain/BaseThreeFMakerInit.sol";

import {IThreeFPolicy} from "src/interfaces/merkle-adapter/capabilities/policies/IThreeFPolicy.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import {MigratablesFactory} from "@symbioticfi/core/src/contracts/common/MigratablesFactory.sol";
import {Test} from "forge-std/Test.sol";

contract BaseThreeFMakerInitTest is Test {
    address private constant DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function test_Create2DeploysBothContractsOnceForAnySender() public {
        vm.chainId(BaseChain.BASE_CHAIN_ID);
        vm.etch(
            DEPLOYER,
            hex"7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffe03601600081602082378035828234f58015156039578182fd5b8082525050506014600cf3"
        );
        vm.etch(BaseChain.THREE_F_REQUESTS_FACTORY, hex"00");
        vm.etch(BaseChain.THREE_F_FACILITY, hex"00");
        address account = makeAddr("Ethereum strategy");
        address sender = makeAddr("permissionless deployer");
        bytes memory initCode = abi.encodePacked(type(BaseThreeFMakerInit).creationCode, abi.encode(account));
        address init = vm.computeCreate2Address(bytes32(0), keccak256(initCode), DEPLOYER);
        address manager = vm.computeCreateAddress(init, 1);
        address factory = vm.computeCreateAddress(init, 2);

        vm.prank(sender);
        (bool success, bytes memory result) = DEPLOYER.call{gas: 5_600_000}(abi.encodePacked(bytes32(0), initCode));
        assertTrue(success);
        assertEq(result, abi.encodePacked(init));
        assertEq(init.code.length, 0);
        address policy = MigratablesFactory(factory).entity(0);
        assertEq(Ownable(factory).owner(), manager);
        assertEq(IThreeFPolicy(policy).account(), manager);
        assertEq(Ownable(policy).owner(), manager);
        (bool aliasAdmin, uint32 delay) = IAccessManager(manager).hasRole(0, BaseChain.l2Alias(account));
        (bool senderAdmin,) = IAccessManager(manager).hasRole(0, sender);
        assertTrue(aliasAdmin);
        assertEq(delay, 0);
        assertFalse(senderAdmin);

        (success,) = DEPLOYER.call{gas: 50_000}(abi.encodePacked(bytes32(0), initCode));
        assertFalse(success);
        assertEq(MigratablesFactory(factory).totalEntities(), 1);
    }
}
