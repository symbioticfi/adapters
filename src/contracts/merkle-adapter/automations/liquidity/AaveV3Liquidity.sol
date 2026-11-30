// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {IAaveV3Liquidity} from "../../../../interfaces/merkle-adapter/automations/liquidity/IAaveV3Liquidity.sol";

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

interface ILiquidityAavePool {
    function getReserveAToken(address asset) external view returns (address);
    function getVirtualUnderlyingBalance(address asset) external view returns (uint128);
}

/// @title AaveV3Liquidity
/// @notice Scalar calculations for Aave V3 withdrawal liquidity.
/// @dev Aave V3.3+ reserve queries. The query assumes the account has no debt.
/// Stateless and permissionless: the query returns underlying token units for the explicitly
/// encoded account, never msg.sender. Failed reads revert and cannot authorize any funding call.
/// RecipeExecutor still enforces the actual balance delta, current Merkle proof and role on every
/// used source. Deploy through ImmutableFactory(type(AaveV3Liquidity).creationCode).create("").
/// @custom:security-contact https://github.com/symbioticfi/adapters/security
contract AaveV3Liquidity is IAaveV3Liquidity {
    /* PUBLIC FUNCTIONS */

    /// @inheritdoc IAaveV3Liquidity
    function liquidity(address pool, address asset, address account) public view returns (uint256) {
        return Math.min(
            IERC20(ILiquidityAavePool(pool).getReserveAToken(asset)).balanceOf(account),
            ILiquidityAavePool(pool).getVirtualUnderlyingBalance(asset)
        );
    }

    /// @inheritdoc IAaveV3Liquidity
    function liquidity(address pool, address asset, address account, uint256 needed) public view returns (uint256) {
        if (needed == 0) return 0;
        return Math.min(needed, liquidity(pool, asset, account));
    }
}
