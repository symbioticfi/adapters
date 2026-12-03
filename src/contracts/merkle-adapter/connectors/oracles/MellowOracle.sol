// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {Oracle} from "./Oracle.sol";

import {IMellowOracle} from "../../../../interfaces/ll-adapter/mellow/IMellowOracle.sol";

/// @title MellowOracle
/// @notice Quotes vault shares from a Mellow Core Vault issuer report.
abstract contract MellowOracle is Oracle {
    /* IMMUTABLES */

    address public immutable ASSET;
    address public immutable ISSUER_ORACLE;
    uint48 public immutable STALENESS_DURATION;
    uint256 private immutable _priceScale;

    /* CONSTRUCTOR */

    /// @param newPriceScale 10**(36 + share decimals - asset decimals) for the raw Mellow report.
    constructor(
        uint256 newMinPrice,
        uint256 newMaxPrice,
        address newAsset,
        address newIssuerOracle,
        uint48 newStalenessDuration,
        uint256 newPriceScale
    ) Oracle(newMinPrice, newMaxPrice) {
        ASSET = newAsset;
        ISSUER_ORACLE = newIssuerOracle;
        STALENESS_DURATION = newStalenessDuration;
        _priceScale = newPriceScale;
    }

    /* INTERNAL FUNCTIONS */

    function _getPrice() internal view override returns (uint256) {
        IMellowOracle.DetailedReport memory report = IMellowOracle(ISSUER_ORACLE).getReport(ASSET);
        uint256 timestamp = report.timestamp;
        if (
            report.isSuspicious || report.priceD18 == 0 || timestamp == 0 || timestamp > block.timestamp
                || block.timestamp - timestamp > STALENESS_DURATION
        ) {
            return 0;
        }

        // The issuer report converts shares into raw assets as shares * 1e18 / priceD18.
        return _priceScale / uint256(report.priceD18);
    }
}
