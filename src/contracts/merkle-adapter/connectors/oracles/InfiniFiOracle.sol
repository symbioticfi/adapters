// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {Oracle} from "./Oracle.sol";

import {
    IInfiniFiOracle,
    INFINIFI_REDEMPTION
} from "../../../../interfaces/merkle-adapter/connectors/oracles/IInfiniFiOracle.sol";
import {IInfiniFiRedeemController} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiRedeemController.sol";

/// @title InfiniFiOracle
/// @notice Quotes one iUSD in USDC with 1e18 precision.
contract InfiniFiOracle is Oracle, IInfiniFiOracle {
    /* IMMUTABLES */

    /// @inheritdoc IInfiniFiOracle
    address public immutable TOKEN_TO_REDEEM;

    /* CONSTRUCTOR */

    /// @notice Creates the bounded iUSD redemption-price oracle.
    constructor(uint256 newMinPrice, uint256 newMaxPrice, address newTokenToRedeem) Oracle(newMinPrice, newMaxPrice) {
        TOKEN_TO_REDEEM = newTokenToRedeem;
    }

    /* INTERNAL FUNCTIONS */

    function _getPrice() internal view virtual override returns (uint256) {
        return _usdcPerReceipt() * 1e12;
    }

    /// @dev Raw six-decimal USDC per whole iUSD.
    function _usdcPerReceipt() internal view returns (uint256) {
        return IInfiniFiRedeemController(INFINIFI_REDEMPTION).receiptToAsset(1e18);
    }
}
