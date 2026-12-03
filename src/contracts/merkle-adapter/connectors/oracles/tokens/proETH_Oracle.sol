// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {MellowOracle} from "../MellowOracle.sol";

/// @title proETH_Oracle
/// @notice Quotes one Ethereum ProETH share in wstETH with 1e18 precision.
contract proETH_Oracle is MellowOracle {
    /* CONSTANTS */

    address public constant TOKEN = 0x14d032b818a24F7D64DeB9287159bC063f07Ec7d;
    address private constant WSTETH = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    address private constant PRO_ETH_ISSUER_ORACLE = 0x3D2373E0BcA7cDC742C9889F81083fB76545CED6;

    /* CONSTRUCTOR */

    /// @notice Creates the oracle with deployment-specific price bounds and maximum report age.
    constructor(uint256 newMinPrice, uint256 newMaxPrice, uint48 newStalenessDuration)
        MellowOracle(newMinPrice, newMaxPrice, WSTETH, PRO_ETH_ISSUER_ORACLE, newStalenessDuration, 1e36)
    {}
}
