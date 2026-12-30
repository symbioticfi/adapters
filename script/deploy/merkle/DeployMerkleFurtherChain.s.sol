// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {DeployAdapterBase} from "../adapters/base/DeployAdapterBase.sol";
import {IGnosisSafe} from "../../utils/interfaces/IGnosisSafe.sol";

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
import {CapabilitiesRegistry} from "src/contracts/merkle-adapter/CapabilitiesRegistry.sol";
import {ThreeFPolicy} from "src/contracts/merkle-adapter/capabilities/policies/ThreeFPolicy.sol";
import {RecipeCapability} from "src/contracts/merkle-adapter/capabilities/RecipeCapability.sol";
import {LiquidLaneConnector} from "src/contracts/merkle-adapter/connectors/LiquidLaneConnector.sol";
import {OracleRegistry} from "src/contracts/merkle-adapter/connectors/OracleRegistry.sol";
import {MerkleAccount} from "src/contracts/merkle-adapter/MerkleAccount.sol";
import {RootRegistry} from "src/contracts/merkle-adapter/RootRegistry.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

import {MigratablesFactory} from "@symbioticfi/core/src/contracts/common/MigratablesFactory.sol";

/// @notice Deploys what Merkle accounts need on a chain without vaults and Merkle adapters. It creates no account.
contract DeployMerkleFurtherChainScript is DeployAdapterBase {
    struct Dependencies {
        address usdc;
        address threeFRequestsFactory;
        address threeFFacility;
        address threeFWhitelist;
        address threeFPolicyFactory;
    }

    error InvalidDependency();
    error InvalidOwner();
    error ManifestAlreadyExists();
    error UnsupportedChain();

    function run() public {
        deploy(
            vm.envAddress("MERKLE_FACTORIES_OWNER"),
            vm.envAddress("MERKLE_REGISTRIES_OWNER"),
            vm.envString("MERKLE_MANIFEST")
        );
    }

    function deploy(address factoriesOwner, address registriesOwner, string memory manifest) public {
        if (vm.exists(manifest)) revert ManifestAlreadyExists();
        Dependencies memory config = dependencies(block.chainid);
        address[2] memory owners = [factoriesOwner, registriesOwner];
        for (uint256 i; i < owners.length; ++i) {
            // A Safe that is added on another chain starts with the signers and the threshold it was created with.
            if (
                owners[i].code.length == 0
                    || _signers(
                            abi.encode(IGnosisSafe(owners[i]).getOwners()),
                            abi.encode(IGnosisSafe(owners[i]).getThreshold())
                        )
                        != _signers(
                            _callEthereum(owners[i], abi.encodeCall(IGnosisSafe.getOwners, ())),
                            _callEthereum(owners[i], abi.encodeCall(IGnosisSafe.getThreshold, ()))
                        )
            ) revert InvalidOwner();
            (address[] memory modules,) = IGnosisSafe(owners[i]).getModulesPaginated(address(1), 1);
            if (modules.length > 0) revert InvalidOwner();
        }
        if (
            config.usdc.code.length == 0 || IERC20Metadata(config.usdc).decimals() != 6
                || config.threeFRequestsFactory.code.length == 0 || config.threeFFacility.code.length == 0
                || config.threeFWhitelist.code.length == 0 || config.threeFPolicyFactory.code.length == 0
                || Ownable(config.threeFPolicyFactory).owner() != factoriesOwner
        ) revert InvalidDependency();
        address policy = MigratablesFactory(config.threeFPolicyFactory).implementation(1);
        if (
            ThreeFPolicy(policy).REQUESTS_FACTORY() != config.threeFRequestsFactory
                || ThreeFPolicy(policy).FACILITY() != config.threeFFacility
        ) revert InvalidDependency();

        _startBroadcast();
        address rootRegistry = address(new RootRegistry(registriesOwner));
        address capabilitiesRegistry = address(new CapabilitiesRegistry(registriesOwner));
        address oracleRegistry = address(new OracleRegistry(registriesOwner));
        address accountFactory = address(new MigratablesFactory(_scriptOwner()));
        MigratablesFactory(accountFactory)
            .whitelist(address(new MerkleAccount(accountFactory, address(0), rootRegistry, capabilitiesRegistry)));
        Ownable(accountFactory).transferOwnership(factoriesOwner);
        address connectorFactory = address(new MigratablesFactory(_scriptOwner()));
        address connector = address(new LiquidLaneConnector(connectorFactory, accountFactory, oracleRegistry));
        MigratablesFactory(connectorFactory).whitelist(connector);
        Ownable(connectorFactory).transferOwnership(factoriesOwner);
        address recipeCapability = address(new RecipeCapability());
        address recipeExecutorFactory = address(new ImmutableFactory(type(RecipeExecutor).creationCode));
        vm.serializeAddress("health", "aave", address(new AaveHealthFactor()));
        vm.serializeAddress("health", "euler", address(new EulerHealthFactor()));
        string memory health = vm.serializeAddress("health", "morphoBlue", address(new MorphoBlueHealthFactor()));
        address morphoLiquidity = address(new MorphoLiquidity());
        vm.serializeAddress("liquidity", "aaveV3", address(new AaveV3Liquidity()));
        vm.serializeAddress("liquidity", "morpho", morphoLiquidity);
        vm.serializeAddress("liquidity", "morphoBlue", morphoLiquidity);
        vm.serializeAddress("liquidity", "euler", address(new EulerLiquidity()));
        _stopBroadcast();

        vm.serializeAddress("threeF", "policyFactory", config.threeFPolicyFactory);
        vm.serializeString("deployment", "fromBlock", vm.toString(block.number));
        vm.serializeAddress("deployment", "recipeCapability", recipeCapability);
        vm.serializeAddress("deployment", "recipeExecutorFactory", recipeExecutorFactory);
        vm.serializeString("deployment", "healthFactors", health);
        vm.serializeString("deployment", "liquidity", vm.serializeBool("liquidity", "capped", true));
        vm.serializeString(
            "deployment", "threeF", vm.serializeAddress("threeF", "requestsFactory", config.threeFRequestsFactory)
        );
        vm.serializeUint("manifest", "chainId", block.chainid);
        vm.serializeAddress("manifest", "factoriesOwner", factoriesOwner);
        vm.serializeAddress("manifest", "registriesOwner", registriesOwner);
        vm.serializeAddress("manifest", "accountFactory", accountFactory);
        vm.serializeAddress("manifest", "rootRegistry", rootRegistry);
        vm.serializeAddress("manifest", "capabilitiesRegistry", capabilitiesRegistry);
        vm.serializeAddress("manifest", "oracleRegistry", oracleRegistry);
        vm.serializeAddress("manifest", "connectorImplementation", connector);
        vm.serializeAddress("manifest", "threeFFacility", config.threeFFacility);
        vm.serializeAddress("manifest", "threeFWhitelist", config.threeFWhitelist);
        vm.writeJson(
            vm.serializeString(
                "manifest",
                "deployment",
                vm.serializeString(
                    "deployment", "liquidLane", vm.serializeAddress("liquidLane", "connectorFactory", connectorFactory)
                )
            ),
            manifest
        );
    }

    /// @dev shortcut: a chain needs 3F's policy factory already there, deploy one here for the first chain without it.
    function dependencies(uint256 chainId) public pure returns (Dependencies memory) {
        if (chainId != 8453) revert UnsupportedChain();
        // https://docs.3f.xyz/protocol/deployments/?chain=base
        return Dependencies({
            usdc: 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913,
            threeFRequestsFactory: 0x5A5641b43Fb4479Ae09c97AEc8588f9887E75943,
            threeFFacility: 0x3f6909F4742cc30F9AcA4131690B4404aC73b180,
            threeFWhitelist: 0x3FcD87948cBF46605D6ded0ed56d3daCcd9daf9e,
            threeFPolicyFactory: 0x29F57Ed0f855f18AEc82146a0b7F15Cab66a1C8d
        });
    }

    /// @dev Asks the node: a script can't switch to a chain with another EVM than the one it was started for.
    function _callEthereum(address target, bytes memory data) internal virtual returns (bytes memory) {
        return vm.rpc(
            "mainnet",
            "eth_call",
            string.concat('[{"to":"', vm.toString(target), '","data":"', vm.toString(data), '"},"latest"]')
        );
    }

    /// @dev A Safe lists its signers by age, which can differ between chains.
    function _signers(bytes memory owners, bytes memory threshold) internal returns (bytes32) {
        return keccak256(abi.encode(vm.sort(abi.decode(owners, (uint256[]))), threshold));
    }
}
