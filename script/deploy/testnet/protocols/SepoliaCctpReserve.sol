// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title SepoliaCctpReserve
/// @notice Gives the Circle testnet messenger a prefunded reserve of the 3F settlement token.
contract SepoliaCctpReserve {
    using SafeERC20 for IERC20;

    error InvalidMessenger();
    error InvalidToken();

    address public immutable token;
    uint32 public immutable remoteDomain;
    bytes32 public immutable remoteToken;
    address internal immutable _deployer;

    address public messenger;

    modifier onlyMessenger() {
        if (messenger != msg.sender) revert InvalidMessenger();
        _;
    }

    constructor(address newToken, uint32 newRemoteDomain, address newRemoteToken) {
        token = newToken;
        remoteDomain = newRemoteDomain;
        remoteToken = bytes32(uint256(uint160(newRemoteToken)));
        _deployer = msg.sender;
    }

    /// @notice Binds this reserve to the local messenger once.
    function bindMessenger(address newMessenger) public {
        if (_deployer != msg.sender || messenger != address(0) || newMessenger.code.length == 0) {
            revert InvalidMessenger();
        }
        messenger = newMessenger;
    }

    /// @notice Returns the settlement token paired with the configured remote token.
    function getLocalToken(uint32 sourceDomain, bytes32 burnToken) public view returns (address) {
        return sourceDomain == remoteDomain && burnToken == remoteToken ? token : address(0);
    }

    /// @notice Checks the deposit already transferred into the reserve by the messenger.
    function burn(address burnToken, uint256 amount) public view onlyMessenger {
        if (burnToken != token || amount > IERC20(token).balanceOf(address(this))) revert InvalidToken();
    }

    /// @notice Releases the corresponding settlement token to the authenticated recipient.
    function mint(uint32 sourceDomain, bytes32 burnToken, address recipient, uint256 amount)
        public
        onlyMessenger
        returns (address)
    {
        if (getLocalToken(sourceDomain, burnToken) == address(0)) revert InvalidToken();
        IERC20(token).safeTransfer(recipient, amount);
        return token;
    }

    /// @notice Releases the settlement tokens and the fee to the authenticated recipients.
    function mint(
        uint32 sourceDomain,
        bytes32 burnToken,
        address recipient,
        address feeRecipient,
        uint256 amount,
        uint256 fee
    ) public onlyMessenger returns (address) {
        if (getLocalToken(sourceDomain, burnToken) == address(0)) revert InvalidToken();
        IERC20(token).safeTransfer(recipient, amount);
        IERC20(token).safeTransfer(feeRecipient, fee);
        return token;
    }
}
