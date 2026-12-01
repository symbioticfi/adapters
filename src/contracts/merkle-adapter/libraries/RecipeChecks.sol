// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {
    IRecipes,
    OP_ADD,
    OP_EQUAL,
    OP_LESS_OR_EQUAL,
    OP_MAX,
    OP_MIN,
    OP_MUL_DIV,
    OP_READ,
    OP_SATURATING_SUB,
    OP_SUB,
    SRC_INPUT,
    SRC_LITERAL,
    SRC_RESULT
} from "../../../interfaces/merkle-adapter/IRecipes.sol";

import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {LibBytes} from "solady/utils/LibBytes.sol";

/// @title RecipeChecks
/// @notice Read-only recipe operations and operand resolution.
library RecipeChecks {
    using Address for address;
    using LibBytes for bytes;
    using Math for uint256;

    function check(bytes[] calldata queries, bytes[] calldata steps, bytes calldata buffer) internal view {
        uint256[] calldata inputs;
        // Only complete words in the original signing buffer can be read.
        assembly ("memory-safe") {
            inputs.offset := buffer.offset
            inputs.length := div(buffer.length, 32)
        }
        IRecipes.State memory state = IRecipes.State({values: new uint256[](steps.length), index: 0});
        for (; state.index < steps.length; ++state.index) {
            (uint8 operation, bytes calldata data) = step(steps[state.index]);
            state.values[state.index] = run(queries, steps, inputs, state, operation, data);
        }
    }

    function run(
        bytes[] calldata queries,
        bytes[] calldata steps,
        uint256[] calldata inputs,
        IRecipes.State memory state,
        uint8 operation,
        bytes calldata operationData
    ) internal view returns (uint256) {
        if (operation == OP_READ) {
            (address target, bytes memory data, uint256[] memory bindings, uint256 offset) =
                abi.decode(queries[abi.decode(operationData, (uint256))], (address, bytes, uint256[], uint256));
            bind(data, bindings, steps, inputs, state);
            bytes memory result = target.functionStaticCall(data);
            if (offset + 32 > result.length) revert IRecipes.InvalidQuery();
            return uint256(result.load(offset));
        } else if (operation <= OP_LESS_OR_EQUAL) {
            (uint256 a, uint256 b) = abi.decode(operationData, (uint256, uint256));
            a = value(a, steps, inputs, state);
            b = value(b, steps, inputs, state);
            if (operation == OP_ADD) return a + b;
            if (operation == OP_SUB) return a - b;
            if (operation == OP_SATURATING_SUB) return a.saturatingSub(b);
            if (operation == OP_MIN) return Math.min(a, b);
            if (operation == OP_MAX) return Math.max(a, b);
            if (operation == OP_MUL_DIV) {
                // The first two packed operands occupy 64 bytes.
                return a * b / value(abi.decode(operationData[64:], (uint256)), steps, inputs, state);
            }
            if (operation == OP_EQUAL ? a != b : a > b) revert IRecipes.CheckFailed();
        } else {
            revert IRecipes.InvalidOperation();
        }
        return 0;
    }

    function step(bytes calldata operationAndData) internal pure returns (uint8 operation, bytes calldata data) {
        return (uint8(operationAndData[0]), operationAndData[1:]);
    }

    function value(uint256 srcAndValue, bytes[] calldata steps, uint256[] calldata inputs, IRecipes.State memory state)
        internal
        pure
        returns (uint256)
    {
        uint8 src = uint8(srcAndValue >> 216);
        uint256 operand = uint216(srcAndValue);
        if (src == SRC_LITERAL) return operand;
        if (src == SRC_INPUT) return inputs[operand];
        if (src != SRC_RESULT) revert IRecipes.InvalidReference();
        if (operand >= state.index || uint8(steps[operand][0]) > OP_MUL_DIV) revert IRecipes.InvalidReference();
        return state.values[operand];
    }

    function bind(
        bytes memory data,
        uint256[] memory bindings,
        bytes[] calldata steps,
        uint256[] calldata inputs,
        IRecipes.State memory state
    ) internal pure {
        uint256 end = 4;
        uint256 bindingsLength = bindings.length;
        uint256 dataLength = data.length;
        for (uint256 i; i < bindingsLength; ++i) {
            uint256 offset = bindings[i] >> 224;
            if (offset < end) revert IRecipes.InvalidCall();
            end = offset + 32;
            if (end > dataLength) revert IRecipes.InvalidCall();
            uint256 boundValue = value(bindings[i], steps, inputs, state);
            assembly ("memory-safe") {
                mstore(add(add(data, 32), offset), boundValue)
            }
        }
    }
}
