// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/// @notice Mellow Core Vault issuer report.
interface IMellowOracle {
    struct DetailedReport {
        uint224 priceD18;
        uint32 timestamp;
        bool isSuspicious;
    }

    /// @notice Returns the most recent report for the asset, including its review status.
    function getReport(address asset) external view returns (DetailedReport memory);
}
