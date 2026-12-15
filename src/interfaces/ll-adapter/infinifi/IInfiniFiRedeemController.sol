// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title IInfiniFiRedeemController
 * @notice Interface for infiniFi's iUSD redemption price and FIFO payout state.
 */
interface IInfiniFiRedeemController {
    /* FUNCTIONS */

    /**
     * @notice Returns the redemption asset.
     */
    function assetToken() external view returns (address);

    /**
     * @notice Returns the receipt token accepted for redemption.
     */
    function receiptToken() external view returns (address);

    /**
     * @notice Returns the redemption value of a raw receipt amount in raw asset units, before liquidity limits.
     */
    function receiptToAsset(uint256 amount) external view returns (uint256);

    /**
     * @notice Returns the number of outstanding requests waiting for funding.
     */
    function queueLength() external view returns (uint256);

    /**
     * @notice Returns the total unfunded receipt amount in the queue.
     */
    function totalEnqueuedRedemptions() external view returns (uint256);

    /**
     * @notice Returns the funded amount ready to claim for a beneficiary, in raw asset units.
     */
    function userPendingClaims(address beneficiary) external view returns (uint256);
}
