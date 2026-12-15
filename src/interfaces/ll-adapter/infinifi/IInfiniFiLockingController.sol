// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title IInfiniFiLockingController
 * @notice Interface for the iUSD locking buckets.
 */
interface IInfiniFiLockingController {
    /* FUNCTIONS */

    /**
     * @notice Returns the receipt token backing the locks.
     */
    function receiptToken() external view returns (address);

    /**
     * @notice Returns the share token for the given weekly unwind duration, or zero for a disabled bucket.
     */
    function shareToken(uint32 unwindingEpochs) external view returns (address);

    /**
     * @notice Returns iUSD per whole locked share in 1e18 precision, or zero for a disabled or empty bucket.
     */
    function exchangeRate(uint32 unwindingEpochs) external view returns (uint256);

    /**
     * @notice Returns the module that records positions once their shares have been burned.
     */
    function unwindingModule() external view returns (address);
}
