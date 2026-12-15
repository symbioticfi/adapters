// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title IInfiniFiLockedPositionToken
 * @notice Interface for the sender restriction on a locked iUSD share token.
 */
interface IInfiniFiLockedPositionToken {
    /* FUNCTIONS */

    /**
     * @notice Returns the first timestamp when the holder can transfer shares, or zero if unrestricted.
     */
    function transferRestrictions(address holder) external view returns (uint256);
}
