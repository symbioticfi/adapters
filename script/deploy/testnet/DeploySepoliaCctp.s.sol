// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {SepoliaInfrastructure} from "./SepoliaInfrastructure.sol";
import {SepoliaCctpReserve} from "./protocols/SepoliaCctpReserve.sol";
import {UpstreamArtifacts} from "./protocols/UpstreamArtifacts.sol";

import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {console2} from "forge-std/console2.sol";

interface ISepoliaTestTokenMessenger {
    struct Roles {
        address owner;
        address rescuer;
        address feeRecipient;
        address denylister;
        address tokenMinter;
        address minFeeController;
    }

    function initialize(Roles calldata roles, uint256 minFee, uint32[] calldata domains, bytes32[] calldata messengers)
        external;
}

interface ISepoliaTestMessageTransmitter {
    function initialize(
        address owner,
        address pauser,
        address rescuer,
        address attesterManager,
        address[] calldata attesters,
        uint256 signatureThreshold,
        uint256 maxMessageBodySize
    ) external;
}

/// @title SepoliaCctpScript
/// @notice Deploys the Circle V2 messenger and transmitter with a testnet-only settlement reserve.
contract SepoliaCctpScript is UpstreamArtifacts {
    error InvalidCctpTestnetConfig();
    error UnsupportedCctpTestnet();

    uint256 internal constant SEPOLIA = SepoliaInfrastructure.CHAIN_ID;
    uint256 internal constant BASE_SEPOLIA = 84_532;
    address internal constant SEPOLIA_SETTLEMENT_TOKEN = SepoliaInfrastructure.USDC;
    address internal constant BASE_SEPOLIA_SETTLEMENT_TOKEN = 0x4EBD6c79CE7927156F5E1Ed972D55CCAa3A66ac3;

    struct Deployment {
        address messenger;
        address transmitter;
        address reserve;
    }

    /// @notice Deploys and initializes the local endpoint using the supplied owner and test attester.
    function run() public returns (Deployment memory deployed) {
        address owner = vm.envAddress("CCTP_TESTNET_OWNER");
        address attester = vm.envAddress("CCTP_TESTNET_ATTESTER");
        vm.startBroadcast();
        deployed = _deploy(owner, attester);
        vm.stopBroadcast();
        console2.log("TokenMessengerV2", deployed.messenger);
        console2.log("MessageTransmitterV2", deployed.transmitter);
        console2.log("Settlement reserve", deployed.reserve);
    }

    function _deploy(address owner, address attester) internal returns (Deployment memory deployed) {
        if (block.chainid != SEPOLIA && block.chainid != BASE_SEPOLIA) revert UnsupportedCctpTestnet();
        bool ethereum = block.chainid == SEPOLIA;
        address token = ethereum ? SEPOLIA_SETTLEMENT_TOKEN : BASE_SEPOLIA_SETTLEMENT_TOKEN;
        if (owner == address(0) || attester == address(0) || token.code.length == 0) revert InvalidCctpTestnetConfig();

        address[] memory attesters = new address[](1);
        attesters[0] = attester;
        deployed.transmitter = address(
            new ERC1967Proxy(
                _deployArtifact("cctp-v2", "MessageTransmitterV2", abi.encode(uint32(ethereum ? 0 : 6), uint32(1))),
                abi.encodeCall(
                    ISepoliaTestMessageTransmitter.initialize, (owner, owner, owner, owner, attesters, 1, 8192)
                )
            )
        );
        deployed.reserve = address(
            new SepoliaCctpReserve(
                token, ethereum ? 6 : 0, ethereum ? BASE_SEPOLIA_SETTLEMENT_TOKEN : SEPOLIA_SETTLEMENT_TOKEN
            )
        );
        deployed.messenger = address(
            new ERC1967Proxy(
                _deployArtifact("cctp-v2", "TokenMessengerV2", abi.encode(deployed.transmitter, uint32(1))),
                abi.encodeCall(
                    ISepoliaTestTokenMessenger.initialize,
                    (
                        ISepoliaTestTokenMessenger.Roles({
                            owner: owner,
                            rescuer: owner,
                            feeRecipient: owner,
                            denylister: owner,
                            tokenMinter: deployed.reserve,
                            minFeeController: owner
                        }),
                        0,
                        new uint32[](0),
                        new bytes32[](0)
                    )
                )
            )
        );
        SepoliaCctpReserve(deployed.reserve).bindMessenger(deployed.messenger);
    }
}
