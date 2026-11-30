// SPDX-License-Identifier: BUSL-1.1
// Copyright (c) 2026 Symbiotic
pragma solidity ^0.8.28;

import {
    ProUSDNeutrOracle
} from "../../../../../src/contracts/merkle-adapter/connectors/oracles/tokens/ProUSDNeutrOracle.sol";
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

contract ProUSDNeutrOracleTest is Test {
    ProUSDNeutrOracle private _oracle;

    function setUp() public {
        _oracle = new ProUSDNeutrOracle(0.5e18, 2e18, 30 hours);
    }

    function testInvertsAndScalesRawSharePriceAtFreshnessBoundary() public {
        vm.warp(31 hours);
        _mockReport(8e29, 1 hours, false);
        assertEq(_oracle.getPrice(), 1.25e18);

        _mockReport(999_696_970_000_000_000_000_000_000_000, 1 hours, false);
        assertEq(_oracle.getPrice(), 1_000_303_121_855_015_725);
    }

    function testRejectsSuspiciousMissingStaleFutureAndOutOfBoundsReports() public {
        vm.warp(31 hours);
        _expectInvalid(1e30, 31 hours, true);
        _expectInvalid(1e30, 1 hours - 1, false);
        _expectInvalid(1e30, 0, false);
        _expectInvalid(1e30, 31 hours + 1, false);
        _expectInvalid(0, 31 hours, false);
        _expectInvalid(4e29, 31 hours, false);
        _expectInvalid(4e30, 31 hours, false);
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

contract ProUSDNeutrOracleMainnetTest is Test {
    function testMainnetUSDCBindingAndReport() public {
        string memory rpc = vm.envOr("ETH_RPC_URL", string(""));
        vm.skip(bytes(rpc).length == 0);
        vm.createSelectFork(rpc, 26_341_397);
        ProUSDNeutrOracle oracle = new ProUSDNeutrOracle(0.5e18, 2e18, 30 hours);

        address vault = 0x305800DaADe579c33712674b139264E0c0a3e16D;
        address queue = 0xf56Ab6dbaFe193f505837C4Ba3e9ec605498Db64;
        assertEq(IMellowRedeemQueueBinding(queue).vault(), vault);
        assertEq(IMellowRedeemQueueBinding(queue).asset(), oracle.ASSET());
        assertEq(IMellowVaultBinding(vault).oracle(), oracle.ISSUER_ORACLE());
        assertEq(IMellowVaultBinding(vault).shareManager(), oracle.TOKEN());
        assertEq(IERC20Metadata(oracle.ASSET()).decimals(), 6);
        assertEq(IERC20Metadata(oracle.TOKEN()).decimals(), 18);
        assertEq(oracle.getPrice(), 1e18);

        vm.warp(block.timestamp + 30 hours + 1);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        oracle.getPrice();
    }
}
