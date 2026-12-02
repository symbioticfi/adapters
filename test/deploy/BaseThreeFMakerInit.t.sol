// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {BaseAccessManagerDeployment} from "script/base-chain/BaseAccessManagerDeployment.sol";
import {BaseChain} from "script/base-chain/BaseChain.sol";
import {BaseThreeFMakerInit} from "script/deploy/base-chain/BaseThreeFMakerInit.sol";
import {ThreeFPolicy} from "src/contracts/merkle-adapter/capabilities/policies/ThreeFPolicy.sol";

import {IThreeFPolicy} from "src/interfaces/merkle-adapter/capabilities/policies/IThreeFPolicy.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import {ICreateX} from "@symbioticfi/core/script/utils/interfaces/ICreateX.sol";
import {MigratablesFactory} from "@symbioticfi/core/src/contracts/common/MigratablesFactory.sol";
import {Test} from "forge-std/Test.sol";

contract BaseThreeFMakerInitTest is Test {
    address private constant DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    function setUp() public {
        vm.chainId(BaseChain.BASE_CHAIN_ID);
        vm.etch(
            BaseAccessManagerDeployment.CREATE_X,
            vm.parseJsonBytes(vm.readFile("test/fixtures/createx.json"), ".runtime")
        );
        vm.etch(
            DEPLOYER,
            hex"7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffe03601600081602082378035828234f58015156039578182fd5b8082525050506014600cf3"
        );
        _mockDeployment(BaseChain.threeFDeployment());
    }

    function test_BaseSepoliaUsesItsOwnFactoryAndDeterministicManager() public {
        address account = makeAddr("Sepolia strategy");
        bytes32 initCodeHash = keccak256(BaseAccessManagerDeployment.initCode(account));
        address mainnetManager = BaseAccessManagerDeployment.predict(initCodeHash);
        vm.chainId(BaseChain.BASE_SEPOLIA_CHAIN_ID);
        BaseChain.ThreeFDeployment memory config = BaseChain.threeFDeployment();
        _mockDeployment(config);
        address manager = BaseAccessManagerDeployment.predict(initCodeHash);
        assertNotEq(manager, mainnetManager);

        (bool success,) = DEPLOYER.call{gas: 5_600_000}(
            abi.encodePacked(bytes32(0), type(BaseThreeFMakerInit).creationCode, abi.encode(account))
        );
        assertTrue(success);
        assertEq(MigratablesFactory(BaseChain.THREE_F_POLICY_FACTORY).totalEntities(), 0);

        address policy = MigratablesFactory(config.policyFactory).entity(0);
        assertEq(IThreeFPolicy(policy).account(), manager);
        assertEq(IThreeFPolicy(policy).REQUESTS_FACTORY(), config.requestsFactory);
        assertEq(IThreeFPolicy(policy).FACILITY(), config.facility);
        (bool admin, uint32 delay) = IAccessManager(manager).hasRole(0, BaseChain.l2Alias(account));
        assertTrue(admin);
        assertEq(delay, 0);
    }

    function test_Create2DeploysTheManagerOnceAndTheSharedFactoryCreatesMorePolicies() public {
        address account = makeAddr("Ethereum strategy");
        address sender = makeAddr("permissionless deployer");
        bytes memory initCode = abi.encodePacked(type(BaseThreeFMakerInit).creationCode, abi.encode(account));
        address init = vm.computeCreate2Address(bytes32(0), keccak256(initCode), DEPLOYER);
        address manager = BaseAccessManagerDeployment.predict(keccak256(BaseAccessManagerDeployment.initCode(account)));
        address factory = BaseChain.THREE_F_POLICY_FACTORY;

        vm.prank(sender);
        (bool success, bytes memory result) = DEPLOYER.call{gas: 5_600_000}(abi.encodePacked(bytes32(0), initCode));
        assertTrue(success);
        assertEq(result, abi.encodePacked(init));
        assertEq(init.code.length, 0);
        address policy = MigratablesFactory(factory).entity(0);
        assertEq(Ownable(factory).owner(), address(0));
        assertEq(IThreeFPolicy(policy).account(), manager);
        assertEq(Ownable(policy).owner(), manager);
        (bool aliasAdmin, uint32 delay) = IAccessManager(manager).hasRole(0, BaseChain.l2Alias(account));
        (bool senderAdmin,) = IAccessManager(manager).hasRole(0, sender);
        assertTrue(aliasAdmin);
        assertEq(delay, 0);
        assertFalse(senderAdmin);

        (success,) = DEPLOYER.call{gas: 5_600_000}(abi.encodePacked(bytes32(0), initCode));
        assertFalse(success);
        assertEq(MigratablesFactory(factory).totalEntities(), 1);

        vm.prank(sender);
        address nextPolicy = MigratablesFactory(factory).create{gas: 975_000}(1, manager, abi.encode(manager));
        assertNotEq(nextPolicy, policy);
        assertEq(MigratablesFactory(factory).entity(1), nextPolicy);
        assertEq(IThreeFPolicy(nextPolicy).account(), manager);
        assertEq(Ownable(nextPolicy).owner(), manager);
    }

    function test_CreateXAddressIsCallerIndependentAndBootstrapReusesTheManager() public {
        address account = makeAddr("Ethereum strategy");
        address alice = makeAddr("Alice");
        address bob = makeAddr("Bob");
        bytes memory code = BaseAccessManagerDeployment.initCode(account);
        address expected = BaseAccessManagerDeployment.predict(keccak256(code));
        uint256 state = vm.snapshotState();

        vm.prank(alice);
        address deployed =
            ICreateX(BaseAccessManagerDeployment.CREATE_X).deployCreate2(BaseAccessManagerDeployment.SALT, code);
        assertEq(deployed, expected);
        assertTrue(vm.revertToState(state));
        vm.prank(bob);
        deployed = ICreateX(BaseAccessManagerDeployment.CREATE_X).deployCreate2(BaseAccessManagerDeployment.SALT, code);
        assertEq(deployed, expected);

        vm.expectRevert(
            abi.encodeWithSelector(ICreateX.FailedContractCreation.selector, BaseAccessManagerDeployment.CREATE_X)
        );
        vm.prank(alice);
        ICreateX(BaseAccessManagerDeployment.CREATE_X).deployCreate2{gas: 3_000_000}(
            BaseAccessManagerDeployment.SALT, code
        );

        (bool admin, uint32 delay) = IAccessManager(expected).hasRole(0, BaseChain.l2Alias(account));
        (bool callerAdmin,) = IAccessManager(expected).hasRole(0, bob);
        assertTrue(admin);
        assertEq(delay, 0);
        assertFalse(callerAdmin);

        code = abi.encodePacked(type(BaseThreeFMakerInit).creationCode, abi.encode(account));
        (bool success,) = DEPLOYER.call{gas: 5_600_000}(abi.encodePacked(bytes32(0), code));
        assertTrue(success);
        address factory = BaseChain.THREE_F_POLICY_FACTORY;
        address policy = MigratablesFactory(factory).entity(0);
        assertEq(IThreeFPolicy(policy).account(), expected);
    }

    function _mockDeployment(BaseChain.ThreeFDeployment memory config) internal {
        vm.etch(config.requestsFactory, hex"00");
        vm.etch(config.facility, hex"00");
        vm.etch(config.policyFactory, type(MigratablesFactory).runtimeCode);
        vm.etch(
            config.policyImplementation,
            address(new ThreeFPolicy(config.policyFactory, config.requestsFactory, config.facility)).code
        );
        // The installed factory has no owner storage until seeded for this test.
        vm.prank(address(0));
        MigratablesFactory(config.policyFactory).whitelist(config.policyImplementation);
    }
}
