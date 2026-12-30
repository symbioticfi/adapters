// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {DeployMerkleFurtherChainScript} from "script/deploy/merkle/DeployMerkleFurtherChain.s.sol";
import {IGnosisSafe} from "script/utils/interfaces/IGnosisSafe.sol";

import {ActionMasker} from "src/contracts/merkle-adapter/libraries/ActionMasker.sol";

import {IAaveV3Pool} from "src/interfaces/aave_v3_adapter/IAaveV3AdapterDependencies.sol";
import {IRecipeCapability} from "src/interfaces/merkle-adapter/capabilities/IRecipeCapability.sol";
import {IThreeFPolicy} from "src/interfaces/merkle-adapter/capabilities/policies/IThreeFPolicy.sol";
import {ILiquidLaneConnector} from "src/interfaces/merkle-adapter/connectors/ILiquidLaneConnector.sol";
import {ICapabilitiesRegistry} from "src/interfaces/merkle-adapter/ICapabilitiesRegistry.sol";
import {IMerkleAccount} from "src/interfaces/merkle-adapter/IMerkleAccount.sol";
import {IRootRegistry} from "src/interfaces/merkle-adapter/IRootRegistry.sol";

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IMigratablesFactory} from "@symbioticfi/core/src/interfaces/common/IMigratablesFactory.sol";
import {IRegistry} from "@symbioticfi/core/src/interfaces/common/IRegistry.sol";

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";

contract DeployMerkleFurtherChainMainnetTest is Test {
    address private constant FACTORIES_OWNER = 0x5721ce64Ee0D772Ce613b62D411350091C544cD0;
    address private constant REGISTRIES_OWNER = 0xf6BB2e64Bd201A862f2Fe5461fc7Ef01e2040b6A;
    address private constant USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
    address private constant POOL = 0xA238Dd80C259a72e81d7e4664a9801593F98d1c5;
    string private constant MANIFEST = "cache/further-chain-mainnet-test.json";

    address private _curator = makeAddr("curator");
    address private _account;

    /// @dev One test: it is the order in which people do it, on one copy of the chain.
    function test_AccountWorksOnACopyOfBase() public {
        if (
            bytes(vm.envOr("ETH_RPC_URL", string(""))).length == 0
                || bytes(vm.envOr("ETH_RPC_URL_BASE", string(""))).length == 0
        ) vm.skip(true, "ETH_RPC_URL and ETH_RPC_URL_BASE are required");
        vm.createSelectFork("base");
        if (vm.exists(MANIFEST)) vm.removeFile(MANIFEST);
        address script = address(new DeployMerkleFurtherChainScript());
        if (REGISTRIES_OWNER.code.length == 0) {
            _addRegistriesOwner();
            vm.expectRevert(DeployMerkleFurtherChainScript.InvalidOwner.selector);
            DeployMerkleFurtherChainScript(script).deploy(FACTORIES_OWNER, REGISTRIES_OWNER, MANIFEST);
            _bringRegistriesOwnerUpToDate();
        }
        DeployMerkleFurtherChainScript(script).deploy(FACTORIES_OWNER, REGISTRIES_OWNER, MANIFEST);
        string memory json = vm.readFile(MANIFEST);
        vm.removeFile(MANIFEST);
        address accountFactory = vm.parseJsonAddress(json, ".accountFactory");
        bytes memory data =
            abi.encode(address(0), abi.encode(IMerkleAccount.InitParams({defaultAdminRoleHolder: _curator})));

        // A stranger's account takes the address that ours would have had. The receipt has the right one.
        uint256 state = vm.snapshotState();
        address expected = IMigratablesFactory(accountFactory).create(1, _curator, data);
        vm.revertToState(state);
        IMigratablesFactory(accountFactory).create(1, makeAddr("stranger"), data);
        vm.recordLogs();
        IMigratablesFactory(accountFactory).create(1, _curator, data);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 grants;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics[0] == IAccessControl.RoleGranted.selector) ++grants;
            if (logs[i].emitter == accountFactory && logs[i].topics[0] == IRegistry.AddEntity.selector) {
                _account = address(uint160(uint256(logs[i].topics[1])));
            }
        }
        assertNotEq(_account, expected);
        assertEq(grants, 1);
        assertTrue(IRegistry(accountFactory).isEntity(_account));
        assertEq(Ownable(_account).owner(), _curator);
        assertEq(IMerkleAccount(_account).getRoleMemberCount(bytes32(0)), 1);
        assertTrue(IMerkleAccount(_account).hasRole(bytes32(0), _curator));
        assertEq(IMerkleAccount(_account).root(), bytes32(0));
        assertEq(IMerkleAccount(_account).getCapabilities().length, 0);

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = IRecipeCapability.execute.selector;
        address capability = vm.parseJsonAddress(json, ".deployment.recipeCapability");
        vm.prank(REGISTRIES_OWNER);
        ICapabilitiesRegistry(vm.parseJsonAddress(json, ".capabilitiesRegistry"))
            .whitelistCapability(_account, capability, selectors);
        vm.prank(_curator);
        IMerkleAccount(_account).addCapability(capability, keccak256(abi.encode(selectors)));
        assertEq(IMerkleAccount(_account).capabilityBySelector(selectors[0]), capability);

        // The first root allows one call that moves nothing. It is the same for every account on Base.
        bytes32 root = 0xd7f63f78c7b591e1e716724993189b00a2829b12b25052e94a71cc01de3c6dfc;
        bytes memory approval = abi.encodeCall(IERC20.approve, (POOL, 0));
        assertEq(_leaf(USDC, approval), root);
        vm.prank(_curator);
        vm.expectRevert(IMerkleAccount.InvalidRoot.selector);
        IMerkleAccount(_account).acceptRoot(root);
        address rootRegistry = vm.parseJsonAddress(json, ".rootRegistry");
        vm.prank(REGISTRIES_OWNER);
        IRootRegistry(rootRegistry).setRoot(_account, root);
        IMerkleAccount.Action[] memory actions = new IMerkleAccount.Action[](1);
        actions[0] = _action(USDC, approval, new bytes32[](0));
        vm.startPrank(_curator);
        IMerkleAccount(_account).acceptRoot(root);
        IMerkleAccount(_account).grantRole(root, _curator);
        vm.expectEmit(USDC);
        emit IERC20.Approval(_account, POOL, 0);
        IMerkleAccount(_account).manage(actions);
        vm.stopPrank();
        assertEq(IMerkleAccount(_account).root(), root);
        assertEq(IERC20(USDC).balanceOf(_account), 0);

        // A second root lets it supply to Aave, and nothing else.
        approval = abi.encodeCall(IERC20.approve, (POOL, 1000e6));
        bytes memory supply = abi.encodeCall(IAaveV3Pool.supply, (USDC, 1000e6, _account, 0));
        bytes32[] memory approvalProof = new bytes32[](1);
        bytes32[] memory supplyProof = new bytes32[](1);
        approvalProof[0] = _leaf(POOL, supply);
        supplyProof[0] = _leaf(USDC, approval);
        root = approvalProof[0] < supplyProof[0]
            ? keccak256(bytes.concat(approvalProof[0], supplyProof[0]))
            : keccak256(bytes.concat(supplyProof[0], approvalProof[0]));
        vm.prank(REGISTRIES_OWNER);
        IRootRegistry(rootRegistry).setRoot(_account, root);
        deal(USDC, _account, 1001e6);
        actions = new IMerkleAccount.Action[](2);
        actions[0] = _action(USDC, approval, approvalProof);
        actions[1] = _action(POOL, supply, supplyProof);
        vm.startPrank(_curator);
        IMerkleAccount(_account).acceptRoot(root);
        IMerkleAccount(_account).grantRole(approvalProof[0], _curator);
        IMerkleAccount(_account).grantRole(supplyProof[0], _curator);
        IMerkleAccount(_account).manage(actions);
        assertEq(IERC20(USDC).balanceOf(_account), 1e6);
        assertApproxEqAbs(IERC20(IAaveV3Pool(POOL).getReserveAToken(USDC)).balanceOf(_account), 1000e6, 2);
        actions = new IMerkleAccount.Action[](1);
        actions[0] = _action(USDC, abi.encodeCall(IERC20.transfer, (_curator, 1e6)), approvalProof);
        vm.expectRevert(IMerkleAccount.InvalidMerkleProof.selector);
        IMerkleAccount(_account).manage(actions);
        vm.stopPrank();

        // 3F's policy factory from before and the new connector factory both take the account.
        assertEq(
            IThreeFPolicy(
                    IMigratablesFactory(vm.parseJsonAddress(json, ".deployment.threeF.policyFactory"))
                        .create(1, _curator, abi.encode(_account))
                )
                .account(),
            _account
        );
        assertEq(
            ILiquidLaneConnector(
                    IMigratablesFactory(vm.parseJsonAddress(json, ".deployment.liquidLane.connectorFactory"))
                        .create(1, _curator, abi.encode(_account, USDC))
                )
                .account(),
            _account
        );
    }

    /// @dev Safe's app adds a Safe with the call that made it on Ethereum, so it starts with the signer of that day.
    function _addRegistriesOwner() internal {
        address[] memory signers = new address[](1);
        signers[0] = 0x8ad6eBb37edaf15bcBaF83EeC2F70f5417e3Fc54;
        bytes memory setup = abi.encodeCall(
            IGnosisSafe.setup,
            (
                signers,
                1,
                0xBD89A1CE4DDe368FFAB0eC35506eEcE0b1fFdc54,
                abi.encodeWithSignature("setupToL2(address)", 0x29fcB43b46531BcA003ddC8FCB67FFE91900C762),
                0xfd0732Dc9E303f09fCEf3a7388Ad10A83459Ec99,
                address(0),
                0,
                0x5afe7A11E7000000000000000000000000000000
            )
        );
        (bool success,) = 0x4e1DCf7AD4e460CfD30791CCC4F9c8a4f820ec67
        .call(
            abi.encodeWithSignature(
                "createProxyWithNonce(address,bytes,uint256)", 0x41675C099F32341bf84BFc5382aF534df5C7461a, setup, 0
            )
        );
        assertTrue(success);
        assertGt(REGISTRIES_OWNER.code.length, 0);
    }

    /// @dev What its signer there sends in one batch.
    function _bringRegistriesOwnerUpToDate() internal {
        uint256 base = vm.activeFork();
        vm.createSelectFork("mainnet");
        address[] memory signers = IGnosisSafe(REGISTRIES_OWNER).getOwners();
        uint256 threshold = IGnosisSafe(REGISTRIES_OWNER).getThreshold();
        vm.selectFork(base);
        vm.startPrank(REGISTRIES_OWNER);
        for (uint256 i; i < signers.length; ++i) {
            if (!IGnosisSafe(REGISTRIES_OWNER).isOwner(signers[i])) {
                IGnosisSafe(REGISTRIES_OWNER).addOwnerWithThreshold(signers[i], 1);
            }
        }
        IGnosisSafe(REGISTRIES_OWNER).changeThreshold(threshold);
        vm.stopPrank();
    }

    function _leaf(address target, bytes memory data) internal pure returns (bytes32) {
        return ActionMasker.mask(target, 0, data, new bytes(data.length));
    }

    function _action(address target, bytes memory data, bytes32[] memory proof)
        internal
        pure
        returns (IMerkleAccount.Action memory)
    {
        return IMerkleAccount.Action({
            target: target, value: 0, data: data, dataMask: new bytes(data.length), proof: proof
        });
    }
}
