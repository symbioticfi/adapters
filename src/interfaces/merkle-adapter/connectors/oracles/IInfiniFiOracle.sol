// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {IOracle} from "../../../ll-adapter/IOracle.sol";

/**
 * @dev Ethereum redemption controller for iUSD to USDC.
 */
address constant INFINIFI_REDEMPTION = 0xCb1747E89a43DEdcF4A2b831a0D94859EFeC7601;

/**
 * @title IInfiniFiOracle
 * @notice Interface for InfiniFi redemption prices in USDC.
 */
interface IInfiniFiOracle is IOracle {
    /* FUNCTIONS */

    /**
     * @notice Returns the iUSD or liUSD token priced by this oracle.
     */
    function TOKEN_TO_REDEEM() external view returns (address);
}
