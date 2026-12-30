// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {DeployMerkleFurtherChainScript} from "script/deploy/merkle/DeployMerkleFurtherChain.s.sol";
import {TestnetToken} from "script/deploy/testnet/protocols/TestnetAssets.sol";
import {IGnosisSafe} from "script/utils/interfaces/IGnosisSafe.sol";

import {ImmutableFactory} from "src/contracts/common/ImmutableFactory.sol";
import {AaveHealthFactor} from "src/contracts/merkle-adapter/automations/health-factors/AaveHealthFactor.sol";
import {EulerHealthFactor} from "src/contracts/merkle-adapter/automations/health-factors/EulerHealthFactor.sol";
import {
    MorphoBlueHealthFactor
} from "src/contracts/merkle-adapter/automations/health-factors/MorphoBlueHealthFactor.sol";
import {AaveV3Liquidity} from "src/contracts/merkle-adapter/automations/liquidity/AaveV3Liquidity.sol";
import {EulerLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/EulerLiquidity.sol";
import {MorphoLiquidity} from "src/contracts/merkle-adapter/automations/liquidity/MorphoLiquidity.sol";
import {RecipeExecutor} from "src/contracts/merkle-adapter/automations/RecipeExecutor.sol";
import {ThreeFPolicy} from "src/contracts/merkle-adapter/capabilities/policies/ThreeFPolicy.sol";
import {RecipeCapability} from "src/contracts/merkle-adapter/capabilities/RecipeCapability.sol";
import {LiquidLaneConnector} from "src/contracts/merkle-adapter/connectors/LiquidLaneConnector.sol";
import {MerkleAccount} from "src/contracts/merkle-adapter/MerkleAccount.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

import {MigratablesFactory} from "@symbioticfi/core/src/contracts/common/MigratablesFactory.sol";

import {SSTORE2} from "solady/utils/SSTORE2.sol";

import {Test} from "forge-std/Test.sol";

contract DeployMerkleFurtherChainHarness is DeployMerkleFurtherChainScript {
    function _startBroadcast() internal override {}
    function _stopBroadcast() internal override {}

    function _scriptOwner() internal view override returns (address) {
        return address(this);
    }

    /// @dev On Ethereum both Safes have the signers 1, 2 and 3, and two of them have to sign.
    function _callEthereum(address, bytes memory data) internal pure override returns (bytes memory) {
        if (bytes4(data) == IGnosisSafe.getThreshold.selector) return abi.encode(2);
        address[] memory signers = new address[](3);
        (signers[0], signers[1], signers[2]) = (address(1), address(2), address(3));
        return abi.encode(signers);
    }
}

contract DeployMerkleFurtherChainTest is Test {
    // Written out here too, so that a wrong address in the script finds no contract.
    address private constant USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
    address private constant REQUESTS_FACTORY = 0x5A5641b43Fb4479Ae09c97AEc8588f9887E75943;
    address private constant FACILITY = 0x3f6909F4742cc30F9AcA4131690B4404aC73b180;
    address private constant REQUEST_WHITELIST = 0x3FcD87948cBF46605D6ded0ed56d3daCcd9daf9e;
    address private constant POLICY_FACTORY = 0x29F57Ed0f855f18AEc82146a0b7F15Cab66a1C8d;

    address private _script;
    address private _factoriesSafe = makeAddr("factories Safe");
    address private _registriesSafe = makeAddr("registries Safe");

    function setUp() public {
        vm.chainId(8453);
        vm.roll(77_222_329);
        _script = address(new DeployMerkleFurtherChainHarness());
        _setSafe(_factoriesSafe, 3, 2, 0);
        _setSafe(_registriesSafe, 3, 2, 0);
        vm.etch(USDC, address(new TestnetToken("USDC", "USDC", 6, address(this))).code);
        vm.etch(REQUESTS_FACTORY, hex"00");
        vm.etch(FACILITY, hex"00");
        vm.etch(REQUEST_WHITELIST, hex"00");
        deployCodeTo("MigratablesFactory.sol:MigratablesFactory", abi.encode(_factoriesSafe), POLICY_FACTORY);
        vm.startPrank(_factoriesSafe);
        MigratablesFactory(POLICY_FACTORY)
            .whitelist(address(new ThreeFPolicy(POLICY_FACTORY, REQUESTS_FACTORY, FACILITY)));
        vm.stopPrank();
    }

    function test_DeploysWhatAnAccountNeeds() public {
        string memory manifest = _newManifest();
        _deploy(manifest);
        string memory json = vm.readFile(manifest);
        assertEq(vm.parseJsonUint(json, ".chainId"), 8453);
        assertTrue(vm.contains(json, '"fromBlock": "77222329"'));
        assertEq(vm.parseJsonAddress(json, ".factoriesOwner"), _factoriesSafe);
        assertEq(vm.parseJsonAddress(json, ".registriesOwner"), _registriesSafe);

        address accountFactory = vm.parseJsonAddress(json, ".accountFactory");
        address rootRegistry = vm.parseJsonAddress(json, ".rootRegistry");
        address capabilitiesRegistry = vm.parseJsonAddress(json, ".capabilitiesRegistry");
        address oracleRegistry = vm.parseJsonAddress(json, ".oracleRegistry");
        address connectorFactory = vm.parseJsonAddress(json, ".deployment.liquidLane.connectorFactory");
        address connector = vm.parseJsonAddress(json, ".connectorImplementation");
        assertEq(Ownable(rootRegistry).owner(), _registriesSafe);
        assertEq(Ownable(capabilitiesRegistry).owner(), _registriesSafe);
        assertEq(Ownable(oracleRegistry).owner(), _registriesSafe);
        assertEq(Ownable(accountFactory).owner(), _factoriesSafe);
        assertEq(Ownable(connectorFactory).owner(), _factoriesSafe);
        assertEq(MigratablesFactory(accountFactory).lastVersion(), 1);
        assertEq(MigratablesFactory(accountFactory).totalEntities(), 0);
        assertEq(MigratablesFactory(connectorFactory).lastVersion(), 1);
        assertEq(MigratablesFactory(connectorFactory).totalEntities(), 0);

        address payable account = payable(MigratablesFactory(accountFactory).implementation(1));
        assertEq(MerkleAccount(account).FACTORY(), accountFactory);
        assertEq(MerkleAccount(account).MERKLE_ADAPTER_FACTORY(), address(0));
        assertEq(MerkleAccount(account).ROOT_REGISTRY(), rootRegistry);
        assertEq(MerkleAccount(account).CAPABILITIES_REGISTRY(), capabilitiesRegistry);
        assertEq(MigratablesFactory(connectorFactory).implementation(1), connector);
        assertEq(LiquidLaneConnector(connector).FACTORY(), connectorFactory);
        assertEq(LiquidLaneConnector(connector).MERKLE_ACCOUNT_FACTORY(), accountFactory);
        assertEq(LiquidLaneConnector(connector).ORACLE_REGISTRY(), oracleRegistry);

        // Contracts without storage or built-in values: what they are is their whole code, so nobody owns them.
        _assertCode(json, ".deployment.recipeCapability", type(RecipeCapability).runtimeCode);
        _assertCode(json, ".deployment.healthFactors.aave", type(AaveHealthFactor).runtimeCode);
        _assertCode(json, ".deployment.healthFactors.euler", type(EulerHealthFactor).runtimeCode);
        _assertCode(json, ".deployment.healthFactors.morphoBlue", type(MorphoBlueHealthFactor).runtimeCode);
        _assertCode(json, ".deployment.liquidity.aaveV3", type(AaveV3Liquidity).runtimeCode);
        _assertCode(json, ".deployment.liquidity.morpho", type(MorphoLiquidity).runtimeCode);
        _assertCode(json, ".deployment.liquidity.morphoBlue", type(MorphoLiquidity).runtimeCode);
        _assertCode(json, ".deployment.liquidity.euler", type(EulerLiquidity).runtimeCode);
        assertTrue(vm.parseJsonBool(json, ".deployment.liquidity.capped"));
        assertEq(Ownable(connector).owner(), address(0));
        assertEq(
            SSTORE2.read(
                ImmutableFactory(vm.parseJsonAddress(json, ".deployment.recipeExecutorFactory")).implementationPointer()
            ),
            type(RecipeExecutor).creationCode
        );

        assertEq(vm.parseJsonAddress(json, ".deployment.threeF.policyFactory"), POLICY_FACTORY);
        assertEq(vm.parseJsonAddress(json, ".deployment.threeF.requestsFactory"), REQUESTS_FACTORY);
        assertEq(vm.parseJsonAddress(json, ".threeFFacility"), FACILITY);
        assertEq(vm.parseJsonAddress(json, ".threeFWhitelist"), REQUEST_WHITELIST);
        vm.removeFile(manifest);
    }

    function test_RevertWhen_ChainIsNotSupported() public {
        vm.chainId(10);
        _refuse(DeployMerkleFurtherChainScript.UnsupportedChain.selector);
    }

    function test_RevertWhen_ManifestExists() public {
        string memory manifest = _newManifest();
        vm.writeFile(manifest, "existing deployment");
        vm.expectRevert(DeployMerkleFurtherChainScript.ManifestAlreadyExists.selector);
        _deploy(manifest);
        assertEq(vm.readFile(manifest), "existing deployment");
        vm.removeFile(manifest);
    }

    function test_RevertWhen_OwnerIsNotTheSafeOfEthereum() public {
        address[2] memory owners = [_factoriesSafe, _registriesSafe];
        for (uint256 i; i < owners.length; ++i) {
            // A Safe that is added on another chain starts with the signers it was created with, often one.
            _refuseSafe(owners[i], 1, 1, 0);
            _refuseSafe(owners[i], 2, 2, 0);
            _refuseSafe(owners[i], 4, 2, 0);
            _refuseSafe(owners[i], 3, 1, 0);
            _refuseSafe(owners[i], 3, 3, 0);
            // A module acts without the signers.
            _refuseSafe(owners[i], 3, 2, 1);
            _setSafe(owners[i], 3, 2, 0);
            vm.etch(owners[i], "");
            _refuse(DeployMerkleFurtherChainScript.InvalidOwner.selector);
            vm.etch(owners[i], hex"00");
        }
    }

    function test_RevertWhen_DependencyIsMissing() public {
        address[5] memory dependencies = [USDC, REQUESTS_FACTORY, FACILITY, REQUEST_WHITELIST, POLICY_FACTORY];
        for (uint256 i; i < dependencies.length; ++i) {
            bytes memory code = dependencies[i].code;
            vm.etch(dependencies[i], "");
            _refuse(DeployMerkleFurtherChainScript.InvalidDependency.selector);
            vm.etch(dependencies[i], code);
        }
        vm.etch(USDC, address(new TestnetToken("USDC", "USDC", 18, address(this))).code);
        _refuse(DeployMerkleFurtherChainScript.InvalidDependency.selector);
    }

    function test_RevertWhen_PolicyFactoryBelongsToSomebodyElse() public {
        vm.prank(_factoriesSafe);
        Ownable(POLICY_FACTORY).transferOwnership(_registriesSafe);
        _refuse(DeployMerkleFurtherChainScript.InvalidDependency.selector);
    }

    function test_RevertWhen_PolicyWasBuiltForOtherContracts() public {
        // 3F's request factory on Ethereum. On Base another protocol's contract has this address.
        _setPolicy(0xDE293185e96a42F4c7d1C6479407920b19012Ca5, FACILITY);
        _refuse(DeployMerkleFurtherChainScript.InvalidDependency.selector);
        _setPolicy(REQUESTS_FACTORY, REQUEST_WHITELIST);
        _refuse(DeployMerkleFurtherChainScript.InvalidDependency.selector);
    }

    function _deploy(string memory manifest) internal {
        DeployMerkleFurtherChainHarness(_script).deploy(_factoriesSafe, _registriesSafe, manifest);
    }

    function _refuse(bytes4 error) internal {
        string memory manifest = _newManifest();
        vm.expectRevert(error);
        _deploy(manifest);
        assertFalse(vm.exists(manifest));
    }

    /// @dev Tests run side by side, so each has a file of its own. What a failed run left behind is removed.
    function _newManifest() internal returns (string memory manifest) {
        manifest = string.concat("cache/further-chain-", vm.toString(abi.encodePacked(msg.sig)), ".json");
        if (vm.exists(manifest)) vm.removeFile(manifest);
    }

    function _refuseSafe(address safe, uint160 signers, uint256 threshold, uint256 modules) internal {
        _setSafe(safe, signers, threshold, modules);
        _refuse(DeployMerkleFurtherChainScript.InvalidOwner.selector);
    }

    /// @dev The signers are 1, 2, 3 and so on. A Safe lists the newest first.
    function _setSafe(address safe, uint160 signers, uint256 threshold, uint256 modules) internal {
        address[] memory owners = new address[](signers);
        for (uint160 i; i < signers; ++i) {
            owners[i] = address(signers - i);
        }
        vm.etch(safe, hex"00");
        vm.mockCall(safe, abi.encodeCall(IGnosisSafe.getOwners, ()), abi.encode(owners));
        vm.mockCall(safe, abi.encodeCall(IGnosisSafe.getThreshold, ()), abi.encode(threshold));
        vm.mockCall(
            safe,
            abi.encodeWithSelector(IGnosisSafe.getModulesPaginated.selector),
            abi.encode(new address[](modules), address(1))
        );
    }

    function _setPolicy(address requestsFactory, address facility) internal {
        vm.mockCall(
            POLICY_FACTORY,
            abi.encodeCall(MigratablesFactory.implementation, (1)),
            abi.encode(new ThreeFPolicy(POLICY_FACTORY, requestsFactory, facility))
        );
    }

    function _assertCode(string memory json, string memory key, bytes memory code) internal view {
        assertEq(vm.parseJsonAddress(json, key).code, code, key);
    }
}
