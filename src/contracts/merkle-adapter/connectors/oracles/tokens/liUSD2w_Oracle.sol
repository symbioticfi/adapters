// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {InfiniFiLockedOracle} from "../InfiniFiLockedOracle.sol";

/// @title liUSD2w_Oracle
/// @notice Mainnet liUSD-2w oracle with fixed USDC price bounds.
/// @dev Reference block 26637318, price 1_222_225_920_925_680_335, bounds 25% / 350%.
contract liUSD2w_Oracle is InfiniFiLockedOracle {
    constructor()
        InfiniFiLockedOracle(
            305_556_480_231_420_083, 4_277_790_723_239_881_172, 0xf1839BeCaF586814D022F16cDb3504ff8D8Ff361, 2
        )
    {}
}
