// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/// @title IEulerLiquidity
/// @notice Interface for Euler vault withdrawal capacity in underlying asset units.
interface IEulerLiquidity {
    /* FUNCTIONS */

    /// @notice Returns the native maxWithdraw of the specified Euler vault for the account.
    function liquidity(address vault, address account) external view returns (uint256);

    /// @notice Returns the smaller of needed and the native maxWithdraw.
    /// @dev Returns zero without querying the vault when needed is zero.
    function liquidity(address vault, address account, uint256 needed) external view returns (uint256);
}
