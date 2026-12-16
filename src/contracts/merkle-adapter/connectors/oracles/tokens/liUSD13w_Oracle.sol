// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD13w_Oracle
/// @notice Mainnet liUSD-13w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_273_809_178_486_310_001, bounds 25% / 350%.
contract liUSD13w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            318_452_294_621_577_500, 4_458_332_124_702_085_003, 0xbd3f9814eB946E617f1d774A6762cDbec0bf087A, 13
        )
    {}
}
