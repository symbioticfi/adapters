// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {Oracle} from "../Oracle.sol";

import {IMellowOracle} from "../../../../../interfaces/ll-adapter/mellow/IMellowOracle.sol";

/// @title ProETHOracle
/// @notice Quotes one Ethereum ProETH share in wstETH with 1e18 precision.
contract ProETHOracle is Oracle {
    /* CONSTANTS */

    address public constant TOKEN = 0x14d032b818a24F7D64DeB9287159bC063f07Ec7d;
    address public constant ASSET = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    address public constant ISSUER_ORACLE = 0x3D2373E0BcA7cDC742C9889F81083fB76545CED6;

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
        // Shares and wstETH both have 18 decimals.
        return 1e36 / uint256(report.priceD18);
    }
}
