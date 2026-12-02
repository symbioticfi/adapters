// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.12;

import {BaseChain} from "./BaseChain.sol";

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {IAccessManager} from "@openzeppelin/contracts/access/manager/IAccessManager.sol";
import {ICreateX} from "@symbioticfi/core/script/utils/interfaces/ICreateX.sol";

/// @notice Deploys the canonical Base AccessManager for an Ethereum strategy via CreateX.
library BaseAccessManagerDeployment {
    address internal constant CREATE_X = 0xba5Ed099633D3B313e4D5F7bdc1305d3c28ba5Ed;
    bytes32 internal constant CREATE_X_CODE_HASH = 0xbd8a7ea8cfca7b4e5f5041d7d4b17bc317c5ce42cfbc42066a00cf26b43eb53f;
    // Zero sender bytes make this permissionless. Byte 20 set to 1 scopes it to the chain.
    bytes32 internal constant SALT = bytes32(uint256(1) << 88);

    error InvalidBaseAccessManager();
    error InvalidCreateX();

    function initCode(address ethereumAccount) internal pure returns (bytes memory) {
        return abi.encodePacked(type(AccessManager).creationCode, abi.encode(BaseChain.l2Alias(ethereumAccount)));
    }

    function predict(bytes32 initCodeHash) internal pure returns (address) {
        bytes32 guardedSalt = keccak256(abi.encode(BaseChain.BASE_CHAIN_ID, SALT));
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), CREATE_X, guardedSalt, initCodeHash)))));
    }

    function getOrCreate(address ethereumAccount) internal returns (address manager) {
        if (block.chainid != BaseChain.BASE_CHAIN_ID || CREATE_X.codehash != CREATE_X_CODE_HASH) {
            revert InvalidCreateX();
        }
        bytes memory code = initCode(ethereumAccount);
        manager = predict(keccak256(code));
        if (manager.code.length == 0 && ICreateX(CREATE_X).deployCreate2(SALT, code) != manager) {
            revert InvalidBaseAccessManager();
        }
        (bool isAdmin, uint32 delay) = IAccessManager(manager).hasRole(0, BaseChain.l2Alias(ethereumAccount));
        if (!isAdmin || delay > 0) revert InvalidBaseAccessManager();
    }
}
