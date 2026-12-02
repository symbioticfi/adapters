// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {
    BASE_CCTP_TOKEN_MESSENGER,
    BASE_THREE_F_REQUESTS_FACTORY,
    BASE_USDC,
    IThreeFBaseManager,
    OP_STACK_ALIAS_OFFSET
} from "../../interfaces/3f-adapter/IThreeFBaseManager.sol";
import {IThreeFRequestFactory} from "../../interfaces/3f-adapter/IThreeFRequestFactory.sol";
import {IThreeFRequest} from "../../interfaces/3f-adapter/IThreeFRequest.sol";
import {IThreeFVaultController} from "../../interfaces/3f-adapter/IThreeFVaultController.sol";
import {ITokenMessengerV2} from "../../interfaces/cctp/ITokenMessengerV2.sol";

import {AccessManager} from "@openzeppelin/contracts/access/manager/AccessManager.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/**
 * @title ThreeFBaseManager
 * @notice Base 3F maker controlled by the Ethereum strategy account's Base alias.
 */
contract ThreeFBaseManager is AccessManager, ReentrancyGuardTransient, IThreeFBaseManager {
    using SafeERC20 for IERC20;

    /* IMMUTABLES */

    /// @inheritdoc IThreeFBaseManager
    address public immutable ethereumAccount;

    /* CONSTRUCTOR */

    constructor(address newEthereumAccount) AccessManager(_alias(newEthereumAccount)) {
        if (newEthereumAccount == address(0)) revert InvalidAccount();
        ethereumAccount = newEthereumAccount;
    }

    /* PUBLIC FUNCTIONS */

    /// @inheritdoc IThreeFBaseManager
    function claimAndBridge(address request) public nonReentrant {
        if (_alias(ethereumAccount) != msg.sender) revert Unauthorized();
        if (
            !IThreeFRequestFactory(BASE_THREE_F_REQUESTS_FACTORY).isRequest(request)
                || IThreeFRequest(request).asset() != BASE_USDC
        ) revert InvalidRequest();
        (uint256 principal, uint256 yield) = IThreeFVaultController(request).balancesOf(address(this));
        if (principal == 0 && yield == 0) return;

        uint256 before = IERC20(BASE_USDC).balanceOf(address(this));
        IThreeFVaultController(request).burnAll(address(this), address(this));
        uint256 afterClaim = IERC20(BASE_USDC).balanceOf(address(this));
        if (afterClaim < before) revert IdleBalanceChanged();
        uint256 amount = afterClaim - before;
        if (amount == 0) return;

        IERC20(BASE_USDC).forceApprove(BASE_CCTP_TOKEN_MESSENGER, amount);
        ITokenMessengerV2(BASE_CCTP_TOKEN_MESSENGER)
            .depositForBurn(amount, 0, bytes32(uint256(uint160(ethereumAccount))), BASE_USDC, bytes32(0), 0, 2000);
        IERC20(BASE_USDC).forceApprove(BASE_CCTP_TOKEN_MESSENGER, 0);
        if (IERC20(BASE_USDC).balanceOf(address(this)) != before) revert IdleBalanceChanged();
    }

    /* INTERNAL FUNCTIONS */

    function _alias(address account) internal pure returns (address) {
        unchecked {
            // OP Stack address aliasing wraps at 160 bits.
            return address(uint160(account) + OP_STACK_ALIAS_OFFSET);
        }
    }
}
