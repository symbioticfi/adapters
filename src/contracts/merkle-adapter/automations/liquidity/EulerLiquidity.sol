// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {IEulerLiquidity} from "../../../../interfaces/merkle-adapter/automations/liquidity/IEulerLiquidity.sol";

import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/// @title EulerLiquidity
/// @notice Scalar withdrawal capacity for Euler vault positions.
/// @custom:security-contact https://github.com/symbioticfi/adapters/security
contract EulerLiquidity is IEulerLiquidity {
    /* PUBLIC FUNCTIONS */

    /// @inheritdoc IEulerLiquidity
    function liquidity(address vault, address account) public view returns (uint256) {
        return IERC4626(vault).maxWithdraw(account);
    }

    /// @inheritdoc IEulerLiquidity
    function liquidity(address vault, address account, uint256 needed) public view returns (uint256) {
        if (needed == 0) return 0;
        return Math.min(needed, liquidity(vault, account));
    }
}
