// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {ILidoLendLiquidity} from "../../../../interfaces/merkle-adapter/automations/liquidity/ILidoLendLiquidity.sol";

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/**
 * @title ILidoLendMarketController
 * @notice Interface for the Lido Lend controller's supply withdrawal limit.
 */
interface ILidoLendMarketController {
    /* FUNCTIONS */

    /**
     * @notice Returns the loan token amount the supplier can withdraw immediately.
     */
    function maxWithdrawableAssets(address supplier) external view returns (uint256);
}

/// @title LidoLendLiquidity
/// @notice Scalar withdrawal capacity for Lido Lend supply positions.
/// @custom:security-contact https://github.com/symbioticfi/adapters/security
contract LidoLendLiquidity is ILidoLendLiquidity {
    /* PUBLIC FUNCTIONS */

    /// @inheritdoc ILidoLendLiquidity
    function liquidity(address controller, address account) public view returns (uint256) {
        return ILidoLendMarketController(controller).maxWithdrawableAssets(account);
    }

    /// @inheritdoc ILidoLendLiquidity
    function liquidity(address controller, address account, uint256 needed) public view returns (uint256) {
        if (needed == 0) return 0;
        return Math.min(needed, liquidity(controller, account));
    }
}
