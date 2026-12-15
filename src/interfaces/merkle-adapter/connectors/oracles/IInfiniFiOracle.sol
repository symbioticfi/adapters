// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

import {IOracle} from "../../../ll-adapter/IOracle.sol";

/**
 * @dev Ethereum gateway, controllers and redemption pair reviewed for these oracles.
 */
address constant INFINIFI_GATEWAY = 0x3f04b65Ddbd87f9CE0A2e7Eb24d80e7fb87625b5;
address constant INFINIFI_LOCKING = 0x1d95cC100D6Cd9C7BbDbD7Cb328d99b3D6037fF7;
address constant INFINIFI_REDEMPTION = 0xCb1747E89a43DEdcF4A2b831a0D94859EFeC7601;
address constant INFINIFI_IUSD = 0x48f9e38f3070AD8945DFEae3FA70987722E3D89c;
address constant INFINIFI_USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;

/**
 * @title IInfiniFiOracle
 * @notice Interface for the Ethereum iUSD and locked iUSD redemption prices in USDC.
 */
interface IInfiniFiOracle is IOracle {
    /* ERRORS */

    /**
     * @notice Raised when the gateway's redemption pair or lock bucket does not match the priced token.
     */
    error InvalidSource();

    /**
     * @notice Raised when the gateway would reject redemption because of unapplied losses.
     */
    error PendingLossesUnapplied();

    /* FUNCTIONS */

    /**
     * @notice Returns the iUSD or liUSD token priced by this oracle.
     */
    function TOKEN_TO_REDEEM() external view returns (address);

    /**
     * @notice Returns the number of weekly unwind epochs for liUSD, or zero for iUSD.
     */
    function UNWINDING_EPOCHS() external view returns (uint32);
}
