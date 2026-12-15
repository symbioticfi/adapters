// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title IInfiniFiYieldSharing
 * @notice Interface for the gateway's pending loss check.
 */
interface IInfiniFiYieldSharing {
    /* FUNCTIONS */

    /**
     * @notice Returns the signed unaccrued yield in receipt units. A negative value blocks withdrawals and redemptions.
     */
    function unaccruedYield() external view returns (int256);
}
