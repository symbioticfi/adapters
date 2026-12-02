// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {ITokenMessengerV2} from "src/interfaces/cctp/ITokenMessengerV2.sol";

/**
 * @title IMessageTransmitterV2
 * @notice Minimal interface for Circle's CCTP v2 MessageTransmitter.
 */
interface IMessageTransmitterV2 {
    /**
     * @notice Returns the CCTP domain of this chain.
     * @return domain Local CCTP domain.
     */
    function localDomain() external view returns (uint32 domain);

    /**
     * @notice Relays an attested message and mints the burned tokens to its recipient.
     * @param message Message emitted on the source domain.
     * @param attestation Circle attestation of the message.
     * @return success Whether the message was received.
     */
    function receiveMessage(bytes calldata message, bytes calldata attestation) external returns (bool success);
}
