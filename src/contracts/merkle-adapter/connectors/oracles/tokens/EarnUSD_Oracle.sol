// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {MellowOracle} from "../MellowOracle.sol";

/// @title EarnUSD_Oracle
/// @notice Quotes one Ethereum EarnUSD share in USDC with 1e18 precision.
contract EarnUSD_Oracle is MellowOracle {
    address public constant TOKEN = 0x4Ce1ac8F43E0E5BD7A346A98aF777bF8fbeA1981;
    address private constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address private constant ISSUER = 0x827044735c9708a2cf850e7Ea37EBa43bc786028;

    constructor(uint256 newMinPrice, uint256 newMaxPrice, uint48 newStalenessDuration)
        MellowOracle(newMinPrice, newMaxPrice, USDC, ISSUER, newStalenessDuration, 1e48)
    {}
}
