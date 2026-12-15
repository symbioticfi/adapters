// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiOracle} from "../InfiniFiOracle.sol";

/// @title iUSD_Oracle
/// @notice Mainnet iUSD oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_000_000_000_000_000_000, bounds 25% / 350%.
contract iUSD_Oracle is InfiniFiOracle {
    constructor()
        InfiniFiOracle(
            250_000_000_000_000_000, 3_500_000_000_000_000_000, 0x48f9e38f3070AD8945DFEae3FA70987722E3D89c, 0
        )
    {}
}
