// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {MellowOracle} from "../../../../../src/contracts/merkle-adapter/connectors/oracles/MellowOracle.sol";
import {EarnETH_Oracle} from "../../../../../src/contracts/merkle-adapter/connectors/oracles/tokens/EarnETH_Oracle.sol";
import {EarnUSD_Oracle} from "../../../../../src/contracts/merkle-adapter/connectors/oracles/tokens/EarnUSD_Oracle.sol";
import {IMellowOracle} from "../../../../../src/interfaces/ll-adapter/mellow/IMellowOracle.sol";

import {Test} from "forge-std/Test.sol";

contract EarnOraclesTest is Test {
    function testPricesWholeSharesInSettlementAsset() public {
        vm.warp(1 days);
        _assertPrice(new EarnETH_Oracle(0.5e18, 2e18, 36 hours), 8e17);
        _assertPrice(new EarnUSD_Oracle(0.5e18, 2e18, 36 hours), 8e29);
    }

    function _assertPrice(MellowOracle oracle, uint224 priceD18) private {
        vm.mockCall(
            oracle.ISSUER_ORACLE(),
            abi.encodeCall(IMellowOracle.getReport, (oracle.ASSET())),
            abi.encode(IMellowOracle.DetailedReport({priceD18: priceD18, timestamp: 1 days, isSuspicious: false}))
        );
        assertEq(oracle.getPrice(), 1.25e18);
    }
}
