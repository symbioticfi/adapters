// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD4w_Oracle
/// @notice Mainnet liUSD-4w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_241_718_562_351_085_653, bounds 25% / 350%.
contract liUSD4w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            310_429_640_587_771_413, 4_346_014_968_228_799_785, 0x66bCF6151D5558AfB47c38B20663589843156078, 4
        )
    {}
}
