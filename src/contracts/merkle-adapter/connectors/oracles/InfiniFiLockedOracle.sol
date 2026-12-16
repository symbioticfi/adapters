// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiOracle} from "./InfiniFiOracle.sol";

import {
    IInfiniFiLockedOracle,
    INFINIFI_LOCKING
} from "../../../../interfaces/merkle-adapter/connectors/oracles/IInfiniFiLockedOracle.sol";
import {IInfiniFiLockingController} from "../../../../interfaces/ll-adapter/infinifi/IInfiniFiLockingController.sol";

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @title InfiniFiLockedOracle
/// @notice Quotes one liUSD share in USDC with 1e18 precision.
contract InfiniFiLockedOracle is InfiniFiOracle, IInfiniFiLockedOracle {
    using Math for uint256;

    /* IMMUTABLES */

    /// @inheritdoc IInfiniFiLockedOracle
    uint32 public immutable UNWINDING_EPOCHS;

    /* CONSTRUCTOR */

    /// @notice Creates the bounded liUSD redemption-price oracle for one lock duration.
    constructor(uint256 newMinPrice, uint256 newMaxPrice, address newTokenToRedeem, uint32 newUnwindingEpochs)
        InfiniFiOracle(newMinPrice, newMaxPrice, newTokenToRedeem)
    {
        UNWINDING_EPOCHS = newUnwindingEpochs;
    }

    /* INTERNAL FUNCTIONS */

    function _getPrice() internal view override returns (uint256) {
        return
            IInfiniFiLockingController(INFINIFI_LOCKING).exchangeRate(UNWINDING_EPOCHS).mulDiv(_usdcPerReceipt(), 1e6);
    }
}
