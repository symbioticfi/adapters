// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {Oracle} from "./Oracle.sol";

import {IInfiniFiGateway} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiGateway.sol";
import {IInfiniFiLockingController} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiLockingController.sol";
import {
    IInfiniFiOracle,
    INFINIFI_GATEWAY,
    INFINIFI_IUSD,
    INFINIFI_LOCKING,
    INFINIFI_REDEMPTION,
    INFINIFI_USDC
} from "../../../../interfaces/merkle-adapter/connectors/oracles/IInfiniFiOracle.sol";
import {IInfiniFiRedeemController} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiRedeemController.sol";
import {IInfiniFiYieldSharing} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiYieldSharing.sol";

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @title InfiniFiOracle
/// @notice Quotes one Ethereum iUSD or liUSD token in USDC with 1e18 precision.
contract InfiniFiOracle is Oracle, IInfiniFiOracle {
    using Math for uint256;

    /* IMMUTABLES */

    /// @inheritdoc IInfiniFiOracle
    address public immutable TOKEN_TO_REDEEM;

    /// @inheritdoc IInfiniFiOracle
    uint32 public immutable UNWINDING_EPOCHS;

    /* CONSTRUCTOR */

    /// @notice Creates a bounded oracle for plain iUSD (zero epochs) or one locked bucket.
    constructor(uint256 newMinPrice, uint256 newMaxPrice, address newTokenToRedeem, uint32 newUnwindingEpochs)
        Oracle(newMinPrice, newMaxPrice)
    {
        if (newTokenToRedeem == address(0)) revert InvalidSource();
        if ((newTokenToRedeem == INFINIFI_IUSD) != (newUnwindingEpochs == 0)) revert InvalidSource();
        TOKEN_TO_REDEEM = newTokenToRedeem;
        UNWINDING_EPOCHS = newUnwindingEpochs;
    }

    /* INTERNAL FUNCTIONS */

    function _getPrice() internal view override returns (uint256) {
        if (
            IInfiniFiGateway(INFINIFI_GATEWAY).getAddress("redeemController") != INFINIFI_REDEMPTION
                || IInfiniFiGateway(INFINIFI_GATEWAY).getAddress("USDC") != INFINIFI_USDC
                || IInfiniFiGateway(INFINIFI_GATEWAY).getAddress("receiptToken") != INFINIFI_IUSD
                || IInfiniFiRedeemController(INFINIFI_REDEMPTION).receiptToken() != INFINIFI_IUSD
                || IInfiniFiRedeemController(INFINIFI_REDEMPTION).assetToken() != INFINIFI_USDC
        ) revert InvalidSource();

        uint256 receipts = 1e18;
        if (UNWINDING_EPOCHS > 0) {
            if (
                IInfiniFiGateway(INFINIFI_GATEWAY).getAddress("lockingController") != INFINIFI_LOCKING
                    || IInfiniFiLockingController(INFINIFI_LOCKING).receiptToken() != INFINIFI_IUSD
                    || IInfiniFiLockingController(INFINIFI_LOCKING).shareToken(UNWINDING_EPOCHS) != TOKEN_TO_REDEEM
            ) revert InvalidSource();
            receipts = IInfiniFiLockingController(INFINIFI_LOCKING).exchangeRate(UNWINDING_EPOCHS);
        }

        address yieldSharing = IInfiniFiGateway(INFINIFI_GATEWAY).getAddress("yieldSharing");
        if (IInfiniFiYieldSharing(yieldSharing).unaccruedYield() < 0) revert PendingLossesUnapplied();

        // The issuer's conversion ratio is raw USDC per 1e18 iUSD. Round only after applying the lock rate.
        return receipts.mulDiv(IInfiniFiRedeemController(INFINIFI_REDEMPTION).receiptToAsset(1e18), 1e6);
    }
}
