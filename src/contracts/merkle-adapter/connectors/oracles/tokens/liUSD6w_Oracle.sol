// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD6w_Oracle
/// @notice Mainnet liUSD-6w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_250_599_759_266_466_431, bounds 25% / 350%.
contract liUSD6w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            312_649_939_816_616_607, 4_377_099_157_432_632_508, 0xb06Cc4548FebfF3D66a680F9c516381c79bC9707, 6
        )
    {}
}
