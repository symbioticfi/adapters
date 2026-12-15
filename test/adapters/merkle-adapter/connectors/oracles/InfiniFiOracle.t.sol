// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {InfiniFiOracle} from "src/contracts/merkle-adapter/connectors/oracles/InfiniFiOracle.sol";

import {IInfiniFiGateway} from "src/interfaces/ll-adapter/infinifi/IInfiniFiGateway.sol";
import {IInfiniFiLockingController} from "src/interfaces/ll-adapter/infinifi/IInfiniFiLockingController.sol";
import {
    IInfiniFiOracle,
    INFINIFI_GATEWAY,
    INFINIFI_IUSD,
    INFINIFI_LOCKING as LOCKING,
    INFINIFI_REDEMPTION as REDEMPTION,
    INFINIFI_USDC
} from "src/interfaces/merkle-adapter/connectors/oracles/IInfiniFiOracle.sol";
import {IInfiniFiRedeemController} from "src/interfaces/ll-adapter/infinifi/IInfiniFiRedeemController.sol";
import {IInfiniFiYieldSharing} from "src/interfaces/ll-adapter/infinifi/IInfiniFiYieldSharing.sol";
import {IOracle} from "src/interfaces/ll-adapter/IOracle.sol";

import {Test} from "forge-std/Test.sol";

contract InfiniFiOracleTest is Test {
    address internal constant YIELD_SHARING = address(0x300);
    address internal constant LOCKED = address(0x400);
    address internal _plain;
    address internal _locked;

    function setUp() public {
        _register("USDC", INFINIFI_USDC);
        _register("receiptToken", INFINIFI_IUSD);
        _register("lockingController", LOCKING);
        _register("redeemController", REDEMPTION);
        _register("yieldSharing", YIELD_SHARING);
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToken, ()), abi.encode(INFINIFI_IUSD));
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.assetToken, ()), abi.encode(INFINIFI_USDC));
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.receiptToken, ()), abi.encode(INFINIFI_IUSD));
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.shareToken, (4)), abi.encode(LOCKED));
        vm.mockCall(YIELD_SHARING, abi.encodeCall(IInfiniFiYieldSharing.unaccruedYield, ()), abi.encode(int256(0)));
        _rates(1e6, 1e18);
        _plain = address(new InfiniFiOracle(1, 2e18, INFINIFI_IUSD, 0));
        _locked = address(new InfiniFiOracle(1, 2e18, LOCKED, 4));
    }

    function testFuzzPricesPreserveSubMicroUsdcPrecision(uint256 assets, uint256 rate) public {
        assets = bound(assets, 1, 1e6);
        rate = bound(rate, 1e18, 2e18);
        _rates(assets, rate);
        assertEq(IOracle(_plain).getPrice(), assets * 1e12);
        assertEq(IOracle(_locked).getPrice(), rate * assets / 1e6);
    }

    function testRejectsWrongTokenKind() public {
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        new InfiniFiOracle(1, 2e18, address(0), 1);
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        new InfiniFiOracle(1, 2e18, INFINIFI_IUSD, 1);
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        new InfiniFiOracle(1, 2e18, LOCKED, 0);
    }

    function testRejectsChangedReceiptOrPaymentToken() public {
        _register("receiptToken", address(1));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_plain).getPrice();
        _register("receiptToken", INFINIFI_IUSD);
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.assetToken, ()), abi.encode(address(1)));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_locked).getPrice();
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.assetToken, ()), abi.encode(INFINIFI_USDC));
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToken, ()), abi.encode(address(1)));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_plain).getPrice();
    }

    function testRejectsGatewayMigration() public {
        _register("lockingController", address(1));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_locked).getPrice();
        assertEq(IOracle(_plain).getPrice(), 1e18);
        _register("USDC", address(1));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_plain).getPrice();
        _register("USDC", INFINIFI_USDC);
        _register("redeemController", address(1));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_plain).getPrice();
    }

    function testRejectsWrongBucketOrBacking() public {
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.shareToken, (4)), abi.encode(address(1)));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_locked).getPrice();
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.receiptToken, ()), abi.encode(address(1)));
        vm.expectRevert(IInfiniFiOracle.InvalidSource.selector);
        IOracle(_locked).getPrice();
        assertEq(IOracle(_plain).getPrice(), 1e18);
    }

    function testRejectsPendingLossAndUnavailableAccounting() public {
        vm.mockCall(YIELD_SHARING, abi.encodeCall(IInfiniFiYieldSharing.unaccruedYield, ()), abi.encode(int256(-1)));
        vm.expectRevert(IInfiniFiOracle.PendingLossesUnapplied.selector);
        IOracle(_plain).getPrice();
        vm.expectRevert(IInfiniFiOracle.PendingLossesUnapplied.selector);
        IOracle(_locked).getPrice();
        _register("yieldSharing", address(0));
        vm.expectRevert();
        IOracle(_locked).getPrice();
    }

    function testRejectsEmptyBucketZeroRedemptionAndExcessiveRate() public {
        _rates(1e6, 0);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_locked).getPrice();
        _rates(0, 1e18);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_plain).getPrice();
        _rates(1e6, 2e18 + 1);
        vm.expectRevert(IOracle.InvalidPrice.selector);
        IOracle(_locked).getPrice();
    }

    function _register(string memory name, address target) internal {
        vm.mockCall(INFINIFI_GATEWAY, abi.encodeCall(IInfiniFiGateway.getAddress, (name)), abi.encode(target));
    }

    function _rates(uint256 assets, uint256 rate) internal {
        vm.mockCall(REDEMPTION, abi.encodeCall(IInfiniFiRedeemController.receiptToAsset, (1e18)), abi.encode(assets));
        vm.mockCall(LOCKING, abi.encodeCall(IInfiniFiLockingController.exchangeRate, (4)), abi.encode(rate));
    }
}
