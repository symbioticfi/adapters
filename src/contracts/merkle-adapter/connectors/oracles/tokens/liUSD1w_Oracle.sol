// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD1w_Oracle
/// @notice Mainnet liUSD-1w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_218_033_879_628_439_240, bounds 25% / 350%.
contract liUSD1w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            304_508_469_907_109_810, 4_263_118_578_699_537_340, 0x12b004719fb632f1E7c010c6F5D6009Fb4258442, 1
        )
    {}
}
