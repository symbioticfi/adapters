// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ImmutableFactory} from "src/contracts/common/ImmutableFactory.sol";
import {
    ILidoLendMarketController,
    LidoLendLiquidity
} from "src/contracts/merkle-adapter/automations/liquidity/LidoLendLiquidity.sol";

import {Test} from "forge-std/Test.sol";

contract LidoLendLiquidityTest is Test {
    address internal constant CONTROLLER = address(0x100);
    address internal constant ACCOUNT = address(0x200);
    address internal _reader;

    function setUp() public {
        _reader = new ImmutableFactory(type(LidoLendLiquidity).creationCode).create("");
    }

    /// forge-config: default.isolate = true
    function test_ZeroNeedSkipsRevertingController() public {
        bytes memory data = abi.encodeCall(ILidoLendMarketController.maxWithdrawableAssets, (ACCOUNT));
        vm.mockCallRevert(CONTROLLER, data, hex"deadbeef");
        vm.expectCall(CONTROLLER, data, 0);
        uint256 amount = LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT, 0);
        vm.snapshotGasLastCall("LidoLendLiquidity", "liquidity_zeroNeed");
        assertEq(amount, 0);
    }

    function test_ReadFailuresPropagate() public {
        vm.mockCallRevert(
            CONTROLLER, abi.encodeCall(ILidoLendMarketController.maxWithdrawableAssets, (ACCOUNT)), hex"deadbeef"
        );
        vm.expectRevert(bytes4(0xdeadbeef));
        LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT);
        vm.expectRevert(bytes4(0xdeadbeef));
        LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT, 1);
    }

    /// forge-config: default.isolate = true
    function test_UsesSupplierLimitAndCapsOnlyWhenNeeded() public {
        _mockLimit(ACCOUNT, 101);
        _mockLimit(address(this), 0);
        uint256 available = LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT);
        vm.snapshotGasLastCall("LidoLendLiquidity", "liquidity");
        assertEq(available, 101);
        uint256 amount = LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT, 100);
        vm.snapshotGasLastCall("LidoLendLiquidity", "liquidity_needed");
        assertEq(amount, 100);
        assertEq(LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT, type(uint256).max), 101);
        assertEq(LidoLendLiquidity(_reader).liquidity(CONTROLLER, address(this), 100), 0);
    }

    function testFuzz_CapsNativeLimit(uint256 available, uint256 needed) public {
        _mockLimit(ACCOUNT, available);
        assertEq(LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT), available);
        assertEq(
            LidoLendLiquidity(_reader).liquidity(CONTROLLER, ACCOUNT, needed), needed < available ? needed : available
        );
    }

    function _mockLimit(address supplier, uint256 limit) internal {
        vm.mockCall(
            CONTROLLER, abi.encodeCall(ILidoLendMarketController.maxWithdrawableAssets, (supplier)), abi.encode(limit)
        );
    }
}

contract LidoLendLiquidityMainnetTest is Test {
    address internal constant CONTROLLER = 0xCF1B266d320CA9c0d4e13eF2C46465962F040e88;
    address internal constant SUPPLIER = 0xd8765FA896be3D30A49B9a7d95453E34E2c7A056;

    function test_MainnetWethSupplyLimitedByMarketLiquidity() public {
        string memory rpc = vm.envOr("ETH_RPC_URL", string(""));
        vm.skip(bytes(rpc).length == 0);
        vm.createSelectFork(rpc, 26_637_682);

        address reader = address(new LidoLendLiquidity());
        uint256 available = 111_602_558_636_321_772_105;
        assertEq(ILidoLendMarketController(CONTROLLER).maxWithdrawableAssets(SUPPLIER), available);
        assertEq(LidoLendLiquidity(reader).liquidity(CONTROLLER, SUPPLIER), available);
        assertEq(LidoLendLiquidity(reader).liquidity(CONTROLLER, SUPPLIER, 1 ether), 1 ether);
        assertEq(LidoLendLiquidity(reader).liquidity(CONTROLLER, SUPPLIER, available + 1), available);
    }
}
