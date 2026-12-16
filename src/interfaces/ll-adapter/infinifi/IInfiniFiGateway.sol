// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

/**
 * @title IInfiniFiGateway
 * @notice Interface for the infiniFi gateway user entry point.
 */
interface IInfiniFiGateway {
    /* ERRORS */

    /**
     * @notice Raised when the gateway rejects a withdrawal or redemption due to unaccrued losses.
     */
    error PendingLossesUnapplied();

    /* FUNCTIONS */

    /**
     * @notice Returns the current address registered under the given protocol identifier.
     */
    function getAddress(string calldata name) external view returns (address);

    /**
     * @notice Mints iUSD for the recipient using USDC from the caller.
     * @return receipts The amount of iUSD minted.
     */
    function mint(address to, uint256 assets) external returns (uint256 receipts);

    /**
     * @notice Mints and locks iUSD using USDC from the caller.
     * @return receipts The iUSD deposited into the lock, before conversion into liUSD shares.
     */
    function mintAndLock(address to, uint256 assets, uint32 unwindingEpochs) external returns (uint256 receipts);

    /**
     * @notice Locks the caller's iUSD in the selected bucket and mints liUSD shares to the recipient.
     */
    function createPosition(uint256 amount, uint32 unwindingEpochs, address recipient) external;

    /**
     * @notice Claims the caller's funded redemption proceeds in USDC.
     */
    function claimRedemption() external;

    /**
     * @notice Redeems iUSD for the underlying asset at the protocol oracle rate.
     * @dev Pulls iUSD from the caller. Pays instantly if the queue is empty and the controller
     * holds or can source sufficient liquidity. Otherwise enqueues the unpaid amount for `to`
     * and returns less than the full value (0 when fully enqueued). Reverts while protocol
     * losses are unaccrued.
     * @param to The asset recipient and queue ticket beneficiary.
     * @param amount The iUSD amount to redeem.
     * @param minAssetsOut The minimum accepted instant asset payout.
     * @return assetsOut The instantly paid asset amount.
     */
    function redeem(address to, uint256 amount, uint256 minAssetsOut) external returns (uint256 assetsOut);

    /**
     * @notice Burns locked iUSD shares and opens an unwinding position for the caller.
     * @dev Pulls liUSD from the caller. The position is keyed by the caller and `block.timestamp`,
     * so a caller cannot open two positions in the same second.
     * @param shares The liUSD share amount to unwind.
     * @param unwindingEpochs The bucket's unwinding duration in epochs.
     */
    function startUnwinding(uint256 shares, uint32 unwindingEpochs) external;

    /**
     * @notice Pays out a completed unwinding position in iUSD to the caller.
     * @dev Reverts while the position is still unwinding or while protocol losses are unaccrued.
     * @param unwindingTimestamp The position's start timestamp.
     */
    function withdraw(uint256 unwindingTimestamp) external;
}
