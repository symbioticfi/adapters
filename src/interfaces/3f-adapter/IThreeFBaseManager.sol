// SPDX-License-Identifier: MIT
pragma solidity ^0.8.4;

address constant BASE_USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
address constant BASE_CCTP_TOKEN_MESSENGER = 0x28b5a0e9C621a5BadaA536219b3a228C8168cf5d;
address constant BASE_THREE_F_REQUESTS_FACTORY = 0x5A5641b43Fb4479Ae09c97AEc8588f9887E75943;
uint160 constant OP_STACK_ALIAS_OFFSET = uint160(0x1111000000000000000000000000000000001111);

/**
 * @title IThreeFBaseManager
 * @notice Interface for redeeming a Base 3F position and bridging its USDC proceeds to Ethereum.
 */
interface IThreeFBaseManager {
    /* ERRORS */

    /// @notice Raised when redemption or bridging changes the pre-existing USDC balance.
    error IdleBalanceChanged();

    /// @notice Raised when the Ethereum strategy account is zero.
    error InvalidAccount();

    /// @notice Raised when the request was not created by the Base 3F request factory.
    error InvalidRequest();

    /// @notice Raised when the caller is not the Ethereum strategy account's Base alias.
    error Unauthorized();

    /* FUNCTIONS */

    /// @notice Returns the Ethereum strategy account receiving the redeemed USDC.
    function ethereumAccount() external view returns (address);

    /**
     * @notice Redeem all shares in a settled request and bridge the received USDC to Ethereum.
     * @dev Only the strategy account's Base alias may call this. A previously redeemed request is a no-op.
     * @param request The Base 3F request to redeem.
     */
    function claimAndBridge(address request) external;
}
