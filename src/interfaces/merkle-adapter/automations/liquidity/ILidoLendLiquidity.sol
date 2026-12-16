// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title ILidoLendLiquidity
 * @notice Interface for Lido Lend supply withdrawal capacity in loan token units.
 */
interface ILidoLendLiquidity {
    /* FUNCTIONS */

    /**
     * @notice Returns the market controller's maxWithdrawableAssets for the supplying account.
     */
    function liquidity(address controller, address account) external view returns (uint256);

    /**
     * @notice Returns the smaller of the remaining funding shortfall and the account's withdrawal capacity.
     * @dev Returns zero without querying the controller when needed is zero.
     */
    function liquidity(address controller, address account, uint256 needed) external view returns (uint256);
}
