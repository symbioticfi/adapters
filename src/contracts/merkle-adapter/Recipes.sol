// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {RecipeChecks} from "./libraries/RecipeChecks.sol";

import {IRecipes, OP_CALL} from "../../interfaces/merkle-adapter/IRecipes.sol";

import {Address} from "@openzeppelin/contracts/utils/Address.sol";

/// @title Recipes
/// @notice Base contract for the stateless interpreter shared by executor and account capability recipes.
/// @dev Authorization and account management belong to the concrete execution wrapper.
abstract contract Recipes is IRecipes {
    using Address for address;

    /* INTERNAL FUNCTIONS */

    function _run(bytes[] calldata queries, bytes[] calldata steps, uint256[] calldata inputs, State memory state)
        internal
        returns (uint256)
    {
        (uint8 operation, bytes calldata operationData) = _step(steps[state.index]);
        if (operation != OP_CALL) return RecipeChecks.run(queries, steps, inputs, state, operation, operationData);
        (address target, bytes memory data, uint256[] memory bindings) =
            abi.decode(operationData, (address, bytes, uint256[]));
        _bind(data, bindings, steps, inputs, state);
        target.functionCall(data);
        return 0;
    }

    function _step(bytes calldata operationAndData) internal pure returns (uint8 operation, bytes calldata data) {
        return RecipeChecks.step(operationAndData);
    }

    function _value(uint256 srcAndValue, bytes[] calldata steps, uint256[] calldata inputs, State memory state)
        internal
        pure
        returns (uint256)
    {
        return RecipeChecks.value(srcAndValue, steps, inputs, state);
    }

    function _bind(
        bytes memory data,
        uint256[] memory bindings,
        bytes[] calldata steps,
        uint256[] calldata inputs,
        State memory state
    ) internal pure {
        RecipeChecks.bind(data, bindings, steps, inputs, state);
    }
}
