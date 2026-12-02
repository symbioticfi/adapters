// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {BaseAccessManagerDeployment} from "../../base-chain/BaseAccessManagerDeployment.sol";
import {BaseChain} from "../../base-chain/BaseChain.sol";

import {IThreeFPolicy} from "src/interfaces/merkle-adapter/capabilities/policies/IThreeFPolicy.sol";

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {Script} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {console2} from "forge-std/console2.sol";

import {IMessageTransmitterV2, ITokenMessengerV2} from "../../utils/interfaces/ICCTPv2.sol";

/**
 * @title DeployBaseAliasPolicy
 * @notice Deploys the alias-controlled AccessManager and its ThreeFPolicy on Base.
 * @dev The manager owns the policy and holds the funds. The Ethereum MerkleAccount's alias authorizes its batches.
 * Uses the shared policy factory and writes a manifest for the Ethereum leaf builder and action scripts.
 */
contract DeployBaseAliasPolicyScript is Script {
    /* ERRORS */

    /// @notice Raised when an external Base dependency is missing or does not match its expected configuration.
    error InvalidBaseDependency();

    /// @notice Raised when an address in the environment is invalid.
    error InvalidConfig();

    /// @notice Raised when the deployed policy differs from the configuration.
    error InvalidDeployment();

    /// @notice Raised when the manifest path already exists.
    error ManifestAlreadyExists();

    /* STRUCTS */

    /**
     * @notice Deployed Base addresses.
     * @param manager Alias-controlled AccessManager on Base.
     * @param policyFactory ThreeFPolicy factory.
     * @param policyImplementation ThreeFPolicy implementation.
     * @param policy ThreeFPolicy bound to and owned by the manager.
     */
    struct Deployment {
        address manager;
        address policyFactory;
        address policyImplementation;
        address policy;
    }

    /* PUBLIC FUNCTIONS */

    /**
     * @notice Deploys the alias-controlled manager and its policy, then writes the manifest.
     * @dev Reads BASE_ALIAS_MANIFEST and BASE_ETHEREUM_ACCOUNT.
     * Refuses to overwrite a manifest. Run on Base with `forge script ... --rpc-url $BASE_RPC_URL --account <deployer>`, adding
     * `--broadcast` to send. A dry run (no `--broadcast`) checks everything but writes no manifest.
     */
    function run() public returns (Deployment memory deployed) {
        string memory manifest = vm.envString("BASE_ALIAS_MANIFEST");
        if (vm.exists(manifest)) revert ManifestAlreadyExists();
        address ethereumAccount = vm.envAddress("BASE_ETHEREUM_ACCOUNT");
        BaseChain.ThreeFDeployment memory config = BaseChain.threeFDeployment();
        _validate(ethereumAccount, config);
        uint256 startBlock = block.number;
        _startBroadcast();
        deployed.manager = BaseAccessManagerDeployment.getOrCreate(ethereumAccount);
        deployed.policyFactory = config.policyFactory;
        deployed.policyImplementation = config.policyImplementation;
        deployed.policy = BaseChain.createThreeFPolicy(config, deployed.manager);
        _stopBroadcast();
        _verify(ethereumAccount, deployed, config);
        if (vm.isContext(VmSafe.ForgeContext.ScriptDryRun)) {
            console2.log("Dry run: the manifest was not written. Add --broadcast to deploy and write", manifest);
            return deployed;
        }
        _writeManifest(manifest, startBlock, ethereumAccount, deployed, config);
    }

    /* INTERNAL FUNCTIONS */

    /**
     * @notice Checks the chain, the external Base dependencies and the configuration before broadcasting.
     * @dev The alias must have empty code so the L1 MerkleAccount controls calls from it.
     */
    function _validate(address ethereumAccount, BaseChain.ThreeFDeployment memory config) internal view {
        if (
            config.requestsFactory.code.length == 0 || config.facility.code.length == 0
                || IERC20Metadata(config.settlementToken).decimals() != 6
        ) revert InvalidBaseDependency();
        if (
            block.chainid == BaseChain.BASE_CHAIN_ID
                && (ITokenMessengerV2(BaseChain.TOKEN_MESSENGER).localMessageTransmitter()
                        != BaseChain.MESSAGE_TRANSMITTER
                    || IMessageTransmitterV2(BaseChain.MESSAGE_TRANSMITTER).localDomain() != BaseChain.BASE_DOMAIN)
        ) revert InvalidBaseDependency();
        if (ethereumAccount == address(0) || BaseChain.l2Alias(ethereumAccount).code.length != 0) {
            revert InvalidConfig();
        }
    }

    /**
     * @notice Checks the alias's immediate admin role, the policy binding and owner.
     * @dev Runs against the simulated or broadcast state, so a dry run proves the configuration too.
     */
    function _verify(address ethereumAccount, Deployment memory deployed, BaseChain.ThreeFDeployment memory config)
        internal
        view
    {
        (bool isAdmin, uint32 delay) = AccessManager(deployed.manager)
            .hasRole(AccessManager(deployed.manager).ADMIN_ROLE(), BaseChain.l2Alias(ethereumAccount));
        if (
            !isAdmin || delay > 0 || IThreeFPolicy(deployed.policy).account() != deployed.manager
                || Ownable(deployed.policy).owner() != deployed.manager
                || IThreeFPolicy(deployed.policy).REQUESTS_FACTORY() != config.requestsFactory
                || IThreeFPolicy(deployed.policy).FACILITY() != config.facility
        ) revert InvalidDeployment();
    }

    /**
     * @notice Writes the alias manifest read by the alias leaf builder and action scripts.
     * @dev Records the Ethereum account, its alias and the manager and policy on Base.
     */
    function _writeManifest(
        string memory path,
        uint256 startBlock,
        address ethereumAccount,
        Deployment memory deployed,
        BaseChain.ThreeFDeployment memory config
    ) internal {
        vm.serializeAddress("threeF", "policyFactory", deployed.policyFactory);
        vm.serializeAddress("threeF", "policyImplementation", deployed.policyImplementation);
        vm.serializeAddress("threeF", "requestsFactory", config.requestsFactory);
        vm.serializeAddress("threeF", "facility", config.facility);
        string memory threeF = vm.serializeAddress("threeF", "policy", deployed.policy);
        vm.serializeUint("manifest", "chainId", block.chainid);
        vm.serializeAddress("manifest", "manager", deployed.manager);
        vm.serializeUint("manifest", "fromBlock", startBlock);
        vm.serializeAddress("manifest", "ethereumAccount", ethereumAccount);
        vm.serializeAddress("manifest", "alias", BaseChain.l2Alias(ethereumAccount));
        vm.serializeAddress("manifest", "factoriesOwner", Ownable(deployed.policyFactory).owner());
        vm.writeJson(vm.serializeString("manifest", "threeF", ""), path);
        vm.writeJson(threeF, path, ".threeF");
    }

    /// @notice Starts broadcasting from the script sender. Test harnesses override it.
    function _startBroadcast() internal virtual {
        vm.startBroadcast();
    }

    /// @notice Stops broadcasting. Test harnesses override it.
    function _stopBroadcast() internal virtual {
        vm.stopBroadcast();
    }
}
