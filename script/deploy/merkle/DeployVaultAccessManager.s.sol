// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {VaultAccessManagerAddress} from "./VaultAccessManagerAddress.sol";

import {TransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {
    AccessManagerUpgradeable
} from "@openzeppelin/contracts-upgradeable/access/manager/AccessManagerUpgradeable.sol";
import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";

/**
 * @title ICreateXVaultAuthority
 * @notice Interface for CreateX CREATE3 deployment.
 */
interface ICreateXVaultAuthority {
    /// @notice Deploy a contract with CreateX sender-protected CREATE3.
    function deployCreate3(bytes32 salt, bytes memory initCode) external payable returns (address);
}

/// @dev Locks implementation storage; proxy storage is initialized in its constructor.
contract VaultAccessManagerImplementation is AccessManagerUpgradeable {
    constructor() {
        _disableInitializers();
    }
}

/// @title DeployVaultAccessManagerScript
/// @notice Deploys a vault's automation authority on Ethereum mainnet, Ethereum Sepolia or Base Sepolia.
contract DeployVaultAccessManagerScript is Script {
    error AlreadyDeployed();
    error InvalidAddress();
    error InvalidDeployment();
    error WrongChain();

    /// @notice Return the deterministic automation authority for a vault.
    function predict(address vault) public view returns (address) {
        return VaultAccessManagerAddress.predict(vault, _deployer());
    }

    /// @notice Deploy an initialized AccessManager proxy with the mainnet deployer as both admin and ProxyAdmin owner.
    function run(address vault) public returns (address manager, address implementation) {
        return run(vault, VaultAccessManagerAddress.MAINNET_DEPLOYER, VaultAccessManagerAddress.MAINNET_DEPLOYER);
    }

    /// @notice Deploy an initialized AccessManager proxy for a vault.
    function run(address vault, address admin, address proxyAdminOwner)
        public
        returns (address manager, address implementation)
    {
        address deployer = _deployer();
        if (vault == address(0) || admin == address(0) || proxyAdminOwner == address(0)) revert InvalidAddress();
        manager = VaultAccessManagerAddress.predict(vault, deployer);
        if (manager.code.length > 0) revert AlreadyDeployed();
        if (VaultAccessManagerAddress.CREATE_X.code.length == 0) revert InvalidDeployment();

        vm.startBroadcast(deployer);
        implementation = address(new VaultAccessManagerImplementation());
        address deployed = ICreateXVaultAuthority(VaultAccessManagerAddress.CREATE_X)
            .deployCreate3(
                VaultAccessManagerAddress.salt(vault, deployer),
                abi.encodePacked(
                    type(TransparentUpgradeableProxy).creationCode,
                    abi.encode(
                        implementation, proxyAdminOwner, abi.encodeCall(AccessManagerUpgradeable.initialize, (admin))
                    )
                )
            );
        vm.stopBroadcast();
        (bool isAdmin,) = AccessManagerUpgradeable(manager).hasRole(0, admin);
        if (deployed != manager || !isAdmin) revert InvalidDeployment();
        console2.log("Vault", vault);
        console2.log("AccessManager", manager);
        console2.log("Implementation", implementation);
    }

    function _deployer() private view returns (address) {
        if (block.chainid == 1) return VaultAccessManagerAddress.MAINNET_DEPLOYER;
        if (block.chainid == 11_155_111 || block.chainid == 84_532) return VaultAccessManagerAddress.TESTNET_DEPLOYER;
        revert WrongChain();
    }
}
