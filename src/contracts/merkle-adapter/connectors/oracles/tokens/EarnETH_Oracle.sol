// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {MellowOracle} from "../MellowOracle.sol";

/// @title EarnETH_Oracle
/// @notice Quotes one Ethereum EarnETH share in WSTETH with 1e18 precision.
contract EarnETH_Oracle is MellowOracle {
    address public constant TOKEN = 0xBBFC8683C8fE8cF73777feDE7ab9574935fea0A4;
    address private constant WSTETH = 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0;
    address private constant ISSUER = 0xAda1f4c24603aB2fe5aBd35BCD12370e98A20358;

    constructor(uint256 newMinPrice, uint256 newMaxPrice, uint48 newStalenessDuration)
        MellowOracle(newMinPrice, newMaxPrice, WSTETH, ISSUER, newStalenessDuration, 1e36)
    {}
}
