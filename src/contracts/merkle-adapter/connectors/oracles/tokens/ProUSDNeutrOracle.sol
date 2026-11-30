// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {Oracle} from "../Oracle.sol";

import {IMellowOracle} from "../../../../../interfaces/ll-adapter/mellow/IMellowOracle.sol";

/// @title ProUSDNeutrOracle
/// @notice Quotes one Ethereum proUSDneutr share in USDC with 1e18 precision.
contract ProUSDNeutrOracle is Oracle {
    /* CONSTANTS */

    address public constant TOKEN = 0x83F3AE1981CFC707A92f6Be9f165313abf773841;
    address public constant ASSET = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address public constant ISSUER_ORACLE = 0x92D1acB373F0B1C60d44C866fBed1e1E3B199787;

    /* IMMUTABLES */

    uint48 public immutable STALENESS_DURATION;

    /* CONSTRUCTOR */

    /// @notice Creates the oracle with deployment-specific price bounds and maximum report age.
    constructor(uint256 newMinPrice, uint256 newMaxPrice, uint48 newStalenessDuration)
        Oracle(newMinPrice, newMaxPrice)
    {
        STALENESS_DURATION = newStalenessDuration;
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

        // Mellow uses assets = shares * 1e18 / priceD18 in raw units.
        // Apply 18 share decimals, 6 USDC decimals and 18 output decimals before rounding.
        return 1e48 / uint256(report.priceD18);
    }
}
