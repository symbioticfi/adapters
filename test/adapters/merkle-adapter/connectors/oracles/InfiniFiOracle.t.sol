// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {InfiniFiLockedOracle} from "src/contracts/merkle-adapter/connectors/oracles/InfiniFiLockedOracle.sol";
import {InfiniFiOracle} from "src/contracts/merkle-adapter/connectors/oracles/InfiniFiOracle.sol";

import {INFINIFI_LOCKING as LOCKING} from "src/interfaces/merkle-adapter/connectors/oracles/IInfiniFiLockedOracle.sol";
import {IInfiniFiLockingController} from "src/interfaces/ll-adapter/infinifi/IInfiniFiLockingController.sol";
import {INFINIFI_REDEMPTION as REDEMPTION} from "src/interfaces/merkle-adapter/connectors/oracles/IInfiniFiOracle.sol";
import {IInfiniFiRedeemController} from "src/interfaces/ll-adapter/infinifi/IInfiniFiRedeemController.sol";
import {IOracle} from "src/interfaces/ll-adapter/IOracle.sol";

import {Test} from "forge-std/Test.sol";

contract InfiniFiOracleTest is Test {
    address internal _plain;
    address internal _locked;

    function setUp() public {
        _plain = address(new InfiniFiOracle(1, 2e18, address(0x300)));
        _locked = address(new InfiniFiLockedOracle(1, 2e18, address(0x400), 4));
    }

    /// forge-config: default.isolate = true
    function testPriceUsesOnlyRedemptionRate() public {
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToAsset, (1e18)), abi.encode(990_000));
        uint256 price = IOracle(_plain).getPrice();
        vm.snapshotGasLastCall("InfiniFiOracle", "getPrice");
        assertEq(price, 0.99e18);
    }

    /// forge-config: default.isolate = true
    function testLockedPricePreservesFullExchangeRate() public {
        _rates(1e6, 1_241_718_562_351_085_653);
        uint256 price = IOracle(_locked).getPrice();
        vm.snapshotGasLastCall("InfiniFiLockedOracle", "getPrice");
        assertEq(price, 1_241_718_562_351_085_653);
    }

    function testFuzzPricesPreserveSubMicroUsdcPrecision(uint256 assets, uint256 rate) public {
        assets = bound(assets, 1, 1e6);
        rate = bound(rate, 1e18, 2e18);
        _rates(assets, rate);
        assertEq(IOracle(_plain).getPrice(), assets * 1e12);
        assertEq(IOracle(_locked).getPrice(), rate * assets / 1e6);
    }

    function testRedemptionFailurePropagatesToBothPrices() public {
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.exchangeRate, (4)), abi.encode(1e18));
        vm.mockCallRevert(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToAsset, (1e18)), hex"deadbeef");
        vm.expectRevert(bytes4(0xdeadbeef));
        IOracle(_plain).getPrice();
        vm.expectRevert(bytes4(0xdeadbeef));
        IOracle(_locked).getPrice();
    }

    function testLockingFailureOnlyAffectsLockedPrice() public {
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToAsset, (1e18)), abi.encode(1e6));
        vm.mockCallRevert(LOCKING, abi.encodeCall(IInfiniFiLockingController.exchangeRate, (4)), hex"deadbeef");
        vm.expectRevert(bytes4(0xdeadbeef));
        IOracle(_locked).getPrice();
        assertEq(IOracle(_plain).getPrice(), 1e18);
    }

    function testRejectsEmptyBucketZeroRedemptionAndExcessiveRate() public {
        _rates(1e6, 0);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_locked).getPrice();
        _rates(0, 1e18);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_plain).getPrice();
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_locked).getPrice();
        _rates(1e6, 2e18 + 1);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_locked).getPrice();
        _rates(2e6 + 1, 1e18);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_plain).getPrice();
    }

    function _rates(uint256 assets, uint256 rate) internal {
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToAsset, (1e18)), abi.encode(assets));
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.exchangeRate, (4)), abi.encode(rate));
    }
}
