// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {proETH_Oracle} from "../../../../../src/contracts/merkle-adapter/connectors/oracles/tokens/proETH_Oracle.sol";
import {IOracle} from "../../../../../src/interfaces/ll-adapter/IOracle.sol";
import {IMellowOracle} from "../../../../../src/interfaces/ll-adapter/mellow/IMellowOracle.sol";

import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {Test} from "forge-std/Test.sol";

interface IMellowRedeemQueueBinding {
    function asset() external view returns (address);
    function vault() external view returns (address);
}

interface IMellowVaultBinding {
    function oracle() external view returns (address);
    function shareManager() external view returns (address);
}

contract ProETHOracleTest is Test {
    proETH_Oracle private _oracle;

    function setUp() public {
        _oracle = new proETH_Oracle(0.5e18, 2e18, 36 hours);
    }

    function testInvertsAndScalesRawSharePriceAtFreshnessBoundary() public {
        vm.warp(37 hours);
        _mockReport(8e17, 1 hours, false);
        assertEq(_oracle.getPrice(), 1.25e18);

        _mockReport(999_696_970_000_000_000, 1 hours, false);
        assertEq(_oracle.getPrice(), 1_000_303_121_855_015_725);
    }

    function testRejectsSuspiciousMissingStaleFutureAndOutOfBoundsReports() public {
        vm.warp(37 hours);
        _expectInvalid(1e18, 37 hours, true);
        _expectInvalid(1e18, 1 hours - 1, false);
        _expectInvalid(1e18, 0, false);
        _expectInvalid(1e18, 37 hours + 1, false);
        _expectInvalid(0, 37 hours, false);
        _expectInvalid(4e17, 37 hours, false);
        _expectInvalid(4e18, 37 hours, false);
    }

    function _mockReport(uint224 priceD18, uint32 timestamp, bool isSuspicious) private {
        vm.mockCall(
            _oracle.ISSUER_ORACLE(),
            abi.encodeCall(IMellowOracle.getReport, (_oracle.ASSET())),
            abi.encode(
                IMellowOracle.DetailedReport({priceD18: priceD18, timestamp: timestamp, isSuspicious: isSuspicious})
            )
        );
    }

    function _expectInvalid(uint224 priceD18, uint32 timestamp, bool isSuspicious) private {
        _mockReport(priceD18, timestamp, isSuspicious);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        _oracle.getPrice();
    }
}

contract ProETHOracleMainnetTest is Test {
    function testMainnetWstETHBindingRejectsSuspiciousReport() public {
        string memory rpc = vm.envOr("ETH_RPC_URL", string(""));
        vm.skip(bytes(rpc).length == 0);
        vm.createSelectFork(rpc, 26_545_325);
        proETH_Oracle oracle = new proETH_Oracle(0.5e18, 2e18, 36 hours);

        address vault = 0xa08e7B3F434b1b7B6c6F4e1569d26e29079ddb8B;
        address queue = 0x0A5c217C91A2DBF4600bB924333A33cD90A27eE4;
        assertEq(IMellowRedeemQueueBinding(queue).vault(), vault);
        assertEq(IMellowRedeemQueueBinding(queue).asset(), oracle.ASSET());
        assertEq(IMellowVaultBinding(vault).oracle(), oracle.ISSUER_ORACLE());
        assertEq(IMellowVaultBinding(vault).shareManager(), oracle.TOKEN());
        assertEq(IERC20Metadata(oracle.ASSET()).decimals(), 18);
        assertEq(IERC20Metadata(oracle.TOKEN()).decimals(), 18);
        assertTrue(IMellowOracle(oracle.ISSUER_ORACLE()).getReport(oracle.ASSET()).isSuspicious);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        oracle.getPrice();
    }
}
