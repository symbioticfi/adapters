// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD8w_Oracle
/// @notice Mainnet liUSD-8w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_260_643_693_918_560_060, bounds 25% / 350%.
contract liUSD8w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            315_160_923_479_640_015, 4_412_252_928_714_960_210, 0xf68b95b7e851170c0e5123a3249dD1Ca46215085, 8
        )
    {}
}
