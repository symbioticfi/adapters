// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IInfiniFiOracle} from "./IInfiniFiOracle.sol";

/**
 * @dev Ethereum locking controller for liUSD to iUSD.
 */
address constant INFINIFI_LOCKING = 0x1d95cC100D6Cd9C7BbDbD7Cb328d99b3D6037fF7;

/**
 * @title IInfiniFiLockedOracle
 * @notice Interface for locked InfiniFi redemption prices in USDC.
 */
interface IInfiniFiLockedOracle is IInfiniFiOracle {
    /* FUNCTIONS */

    /**
     * @notice Returns the weekly unwind duration for the priced liUSD bucket.
     */
    function UNWINDING_EPOCHS() external view returns (uint32);
}
