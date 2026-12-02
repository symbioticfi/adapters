// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {BaseChain} from "script/base-chain/BaseChain.sol";
import {BaseThreeFMakerInit} from "script/deploy/base-chain/BaseThreeFMakerInit.sol";
import {SepoliaCctpScript} from "script/deploy/testnet/DeploySepoliaCctp.s.sol";
import {ITokenMessengerV2, IMessageTransmitterV2} from "script/utils/interfaces/ICCTPv2.sol";

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";

interface ICctpTestRoute {
    function enableAttester(address attester) external;
    function addRemoteTokenMessenger(uint32 domain, bytes32 tokenMessenger) external;
    function usedNonces(bytes32 nonce) external view returns (uint256);
}

contract CctpTestToken is ERC20 {
    constructor() ERC20("Test settlement token", "TestUSDC") {}

    function mint(address recipient, uint256 amount) public {
        _mint(recipient, amount);
    }
}

contract SepoliaCctpTest is Test, SepoliaCctpScript {
    bytes32 private constant _MESSAGE_SENT = keccak256("MessageSent(bytes)");
    bytes32 private constant _DEPOSIT_FOR_BURN =
        keccak256("DepositForBurn(address,uint256,address,bytes32,uint32,bytes32,bytes32,uint256,uint32,bytes)");
    bytes32 private constant _MESSAGE_RECEIVED =
        keccak256("MessageReceived(address,uint32,bytes32,bytes32,uint32,bytes)");

    bytes32 private constant _PORTAL_DEPOSIT = keccak256("TransactionDeposited(address,address,uint256,bytes)");

    struct CuratorCall {
        bytes data;
        address target;
    }

    function test_RoundTripUsesCircleWireFormatAndRejectsReplays() public {
        address owner = makeAddr("owner");
        (address attester, uint256 attesterKey) = makeAddrAndKey("attester");
        (, uint256 otherKey) = makeAddrAndKey("other");
        address merkle = makeAddr("Ethereum Merkle account");
        address manager = makeAddr("Base AccessManager");
        address tokenCode = address(new CctpTestToken());
        vm.etch(SEPOLIA_SETTLEMENT_TOKEN, tokenCode.code);
        vm.etch(BASE_SEPOLIA_SETTLEMENT_TOKEN, tokenCode.code);

        vm.chainId(SEPOLIA);
        Deployment memory eth = _deploy(owner, attester);
        vm.chainId(BASE_SEPOLIA);
        Deployment memory base = _deploy(owner, attester);
        assertEq(IMessageTransmitterV2(eth.transmitter).localDomain(), 0);
        assertEq(IMessageTransmitterV2(base.transmitter).localDomain(), 6);
        assertEq(ITokenMessengerV2(base.messenger).localMessageTransmitter(), base.transmitter);
        vm.startPrank(owner);
        ICctpTestRoute(eth.messenger).addRemoteTokenMessenger(6, bytes32(uint256(uint160(base.messenger))));
        ICctpTestRoute(base.messenger).addRemoteTokenMessenger(0, bytes32(uint256(uint160(eth.messenger))));
        vm.stopPrank();

        CctpTestToken(SEPOLIA_SETTLEMENT_TOKEN).mint(merkle, 25e6);
        CctpTestToken(BASE_SEPOLIA_SETTLEMENT_TOKEN).mint(base.reserve, 25e6);
        bytes memory outbound = _deposit(eth, SEPOLIA_SETTLEMENT_TOKEN, merkle, 6, manager, 25e6, bytes32(uint256(1)));
        vm.expectRevert();
        IMessageTransmitterV2(base.transmitter).receiveMessage(outbound, _attestation(outbound, otherKey));
        assertEq(CctpTestToken(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 0);

        _receive(base, outbound, attesterKey);
        assertEq(CctpTestToken(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 25e6);
        assertEq(CctpTestToken(SEPOLIA_SETTLEMENT_TOKEN).balanceOf(merkle), 0);
        vm.expectRevert();
        IMessageTransmitterV2(base.transmitter).receiveMessage(outbound, _attestation(outbound, attesterKey));

        bytes memory inbound =
            _deposit(base, BASE_SEPOLIA_SETTLEMENT_TOKEN, manager, 0, merkle, 25e6, bytes32(uint256(2)));
        _receive(eth, inbound, attesterKey);
        assertEq(CctpTestToken(SEPOLIA_SETTLEMENT_TOKEN).balanceOf(merkle), 25e6);
        assertEq(CctpTestToken(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 0);
        assertEq(CctpTestToken(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(base.reserve), 25e6);
    }

    function test_DeployedTestnetPairRoundTripsUsingRealSettlementTokens() public {
        string memory sepoliaRPC = vm.envOr("CCTP_SEPOLIA_RPC_URL", string(""));
        string memory baseRPC = vm.envOr("CCTP_BASE_SEPOLIA_RPC_URL", string(""));
        vm.skip(bytes(sepoliaRPC).length == 0 || bytes(baseRPC).length == 0);
        uint256 sepoliaFork = vm.createFork(sepoliaRPC);
        uint256 baseFork = vm.createFork(baseRPC);
        string memory manifest = vm.readFile("script/deploy/testnet/cctp-deployments.json");
        Deployment memory eth = _endpoint(manifest, ".sepolia.");
        Deployment memory base = _endpoint(manifest, ".baseSepolia.");
        address owner = vm.parseJsonAddress(manifest, ".attester");
        (address forkAttester, uint256 forkKey) = makeAddrAndKey("fork-only attester");
        address merkle = makeAddr("Sepolia strategy");
        address manager = makeAddr("Base Sepolia manager");

        vm.selectFork(sepoliaFork);
        vm.prank(owner);
        ICctpTestRoute(eth.transmitter).enableAttester(forkAttester);
        CctpTestToken(SEPOLIA_SETTLEMENT_TOKEN).mint(merkle, 1e6);
        bytes memory outbound = _deposit(eth, SEPOLIA_SETTLEMENT_TOKEN, merkle, 6, manager, 1e6, bytes32(uint256(1)));

        vm.selectFork(baseFork);
        vm.prank(owner);
        ICctpTestRoute(base.transmitter).enableAttester(forkAttester);
        _receive(base, outbound, forkKey);
        assertEq(ERC20(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 1e6);
        bytes memory inbound =
            _deposit(base, BASE_SEPOLIA_SETTLEMENT_TOKEN, manager, 0, merkle, 1e6, bytes32(uint256(2)));

        vm.selectFork(sepoliaFork);
        _receive(eth, inbound, forkKey);
        assertEq(ERC20(SEPOLIA_SETTLEMENT_TOKEN).balanceOf(merkle), 1e6);
    }

    function test_CuratorSepoliaBridgeRoundTrip() public {
        string memory fixturePath = vm.envOr("CCTP_CURATOR_BRIDGE_FIXTURE", string(""));
        string memory ethURL = vm.envOr("CCTP_SEPOLIA_RPC_URL", string(""));
        string memory baseURL = vm.envOr("CCTP_BASE_SEPOLIA_RPC_URL", string(""));
        vm.skip(bytes(fixturePath).length == 0 || bytes(ethURL).length == 0 || bytes(baseURL).length == 0);
        string memory fixture = vm.readFile(fixturePath);
        address account = vm.parseJsonAddress(fixture, ".account");
        address manager = vm.parseJsonAddress(fixture, ".manager");
        string memory manifest = vm.readFile("script/deploy/testnet/cctp-deployments.json");
        Deployment memory eth = _endpoint(manifest, ".sepolia.");
        Deployment memory base = _endpoint(manifest, ".baseSepolia.");
        address deployer = vm.parseJsonAddress(manifest, ".attester");
        (address attester, uint256 key) = makeAddrAndKey("fork-only curator attester");
        uint256 ethFork = vm.createFork(ethURL);
        uint256 baseFork = vm.createSelectFork(baseURL);
        vm.prank(deployer);
        ICctpTestRoute(base.transmitter).enableAttester(attester);
        (bool ok,) = address(0x4e59b44847b379578588920cA78FbF26c0B4956C)
            .call(abi.encodePacked(bytes32(0), type(BaseThreeFMakerInit).creationCode, abi.encode(account)));
        assertTrue(ok);
        assertGt(manager.code.length, 0);

        vm.selectFork(ethFork);
        vm.prank(deployer);
        ICctpTestRoute(eth.transmitter).enableAttester(attester);
        CctpTestToken(SEPOLIA_SETTLEMENT_TOKEN).mint(account, 1e6);
        vm.recordLogs();
        CuratorCall[] memory outbound = abi.decode(vm.parseJson(fixture, ".outbound"), (CuratorCall[]));
        for (uint256 i; i < outbound.length; ++i) {
            _curatorCall(outbound[i].target, outbound[i].data, account);
        }
        bytes memory toBase = _recordedMessage(eth, bytes32(uint256(3)));
        assertEq(ERC20(SEPOLIA_SETTLEMENT_TOKEN).allowance(account, eth.messenger), 0);

        vm.selectFork(baseFork);
        _receive(base, toBase, key);
        assertEq(ERC20(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 1e6);

        vm.selectFork(ethFork);
        vm.recordLogs();
        CuratorCall[] memory inbound = abi.decode(vm.parseJson(fixture, ".inbound"), (CuratorCall[]));
        for (uint256 i; i < inbound.length; ++i) {
            _curatorCall(inbound[i].target, inbound[i].data, account);
        }
        Vm.Log[] memory logs = vm.getRecordedLogs();

        vm.selectFork(baseFork);
        vm.recordLogs();
        uint256 deposits;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == 0x49f53e41452C74589E85cA1677426Ba426459e85 && logs[i].topics[0] == _PORTAL_DEPOSIT) {
                address aliasAddress = address(uint160(uint256(logs[i].topics[1])));
                assertEq(aliasAddress, BaseChain.l2Alias(account));
                assertEq(address(uint160(uint256(logs[i].topics[2]))), manager);
                bytes memory opaque = abi.decode(logs[i].data, (bytes));
                bytes memory payload = new bytes(opaque.length - 73);
                for (uint256 j; j < payload.length; ++j) {
                    payload[j] = opaque[j + 73];
                }
                _curatorCall(manager, payload, aliasAddress);
                ++deposits;
            }
        }
        assertEq(deposits, inbound.length);
        assertEq(ERC20(BASE_SEPOLIA_SETTLEMENT_TOKEN).allowance(manager, base.messenger), 0);
        assertEq(ERC20(BASE_SEPOLIA_SETTLEMENT_TOKEN).balanceOf(manager), 0);
        bytes memory toEthereum = _recordedMessage(base, bytes32(uint256(4)));

        vm.selectFork(ethFork);
        _receive(eth, toEthereum, key);
        assertEq(ERC20(SEPOLIA_SETTLEMENT_TOKEN).balanceOf(account), 1e6);
    }

    function _curatorCall(address target, bytes memory data, address sender) internal {
        vm.prank(sender, address(this));
        (bool success, bytes memory result) = target.call(data);
        if (!success) {
            assembly ("memory-safe") {
                revert(add(result, 32), mload(result))
            }
        }
    }

    function test_RejectsMainnetBeforeLoadingArtifacts() public {
        vm.chainId(1);
        vm.expectRevert(UnsupportedCctpTestnet.selector);
        this.deployOnCurrentChain();
    }

    function deployOnCurrentChain() external {
        _deploy(address(1), address(2));
    }

    function _endpoint(string memory manifest, string memory prefix) internal pure returns (Deployment memory) {
        return Deployment({
            messenger: vm.parseJsonAddress(manifest, string.concat(prefix, "messenger")),
            transmitter: vm.parseJsonAddress(manifest, string.concat(prefix, "transmitter")),
            reserve: vm.parseJsonAddress(manifest, string.concat(prefix, "reserve"))
        });
    }

    function _deposit(
        Deployment memory source,
        address asset,
        address sender,
        uint32 destination,
        address recipient,
        uint256 amount,
        bytes32 nonce
    ) internal returns (bytes memory message) {
        vm.chainId(destination == 6 ? SEPOLIA : BASE_SEPOLIA);
        vm.recordLogs();
        vm.startPrank(sender);
        ERC20(asset).approve(source.messenger, amount);
        ITokenMessengerV2(source.messenger)
            .depositForBurn(amount, destination, bytes32(uint256(uint160(recipient))), asset, bytes32(0), 0, 2000);
        vm.stopPrank();
        return _recordedMessage(source, nonce);
    }

    function _recordedMessage(Deployment memory source, bytes32 nonce) internal returns (bytes memory message) {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bool sawDeposit;
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == source.messenger && logs[i].topics[0] == _DEPOSIT_FOR_BURN) sawDeposit = true;
            if (logs[i].emitter == source.transmitter && logs[i].topics[0] == _MESSAGE_SENT) {
                message = abi.decode(logs[i].data, (bytes));
            }
        }
        assertTrue(sawDeposit);
        assertEq(message.length, 376);
        assembly ("memory-safe") {
            mstore(add(message, 44), nonce)
        }
        message[146] = 0x07;
        message[147] = 0xd0;
    }

    function _receive(Deployment memory destination, bytes memory message, uint256 key) internal {
        vm.chainId(IMessageTransmitterV2(destination.transmitter).localDomain() == 0 ? SEPOLIA : BASE_SEPOLIA);
        vm.recordLogs();
        assertTrue(IMessageTransmitterV2(destination.transmitter).receiveMessage(message, _attestation(message, key)));
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == destination.transmitter && logs[i].topics[0] == _MESSAGE_RECEIVED) {
                assertEq(ICctpTestRoute(destination.transmitter).usedNonces(logs[i].topics[2]), 1);
                return;
            }
        }
        fail("MessageReceived missing");
    }

    function _attestation(bytes memory message, uint256 key) internal pure returns (bytes memory) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, keccak256(message));
        return abi.encodePacked(r, s, v);
    }
}
