// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/**
 * @title IAaveV3Liquidity
 * @notice Interface for scalar, asset-denominated Aave V3 withdrawal queries.
 * @dev Queries assume a debt-free account. The protocol and approved guarded leaves enforce execution checks.
 */
interface IAaveV3Liquidity {
    /* FUNCTIONS */

    /**
     * @notice Returns the minimum of the account's aToken balance and Aave's virtual underlying liquidity.
     * @dev Matches AaveV3Adapter liquidity sizing. Values are underlying asset units.
     */
    function liquidity(address pool, address asset, address account) external view returns (uint256);

    /**
     * @notice Returns liquidity capped by needed, or zero without protocol reads when needed is zero.
     * @dev Uses the same supply-only calculation as liquidity(pool, asset, account).
     * Bind needed to the recipe's remaining funding shortfall to preserve source priority.
     * @param needed Maximum required amount in underlying asset units.
     */
    function liquidity(address pool, address asset, address account, uint256 needed) external view returns (uint256);
}
