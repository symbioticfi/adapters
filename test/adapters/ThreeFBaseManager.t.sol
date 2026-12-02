// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {ThreeFBaseManager} from "src/contracts/3f-adapter/ThreeFBaseManager.sol";

import {
    BASE_CCTP_TOKEN_MESSENGER,
    BASE_THREE_F_REQUESTS_FACTORY,
    BASE_USDC,
    IThreeFBaseManager,
    OP_STACK_ALIAS_OFFSET
} from "src/interfaces/3f-adapter/IThreeFBaseManager.sol";

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Test} from "forge-std/Test.sol";

contract BaseClaimUSDC is ERC20 {
    constructor() ERC20("USDC", "USDC") {}

    function mint(address receiver, uint256 amount) public {
        _mint(receiver, amount);
    }
}

contract BaseClaimRequest {
    address public immutable asset;
    uint256 public proceeds;

    constructor(address newAsset) {
        asset = newAsset;
    }

    function setProceeds(uint256 newProceeds) public {
        proceeds = newProceeds;
    }

    function balancesOf(address) public view returns (uint256, uint256) {
        return (proceeds, 0);
    }

    function burnAll(address owner, address receiver) public returns (uint256, uint256, uint256, uint256) {
        require(owner == msg.sender && receiver == owner);
        uint256 amount = proceeds;
        proceeds = 0;
        BaseClaimUSDC(asset).mint(receiver, amount);
        return (amount, 0, amount, 0);
    }
}

contract BaseClaimRequests {
    address public immutable request;

    constructor(address newRequest) {
        request = newRequest;
    }

    function isRequest(address candidate) public view returns (bool) {
        return candidate == request;
    }
}

contract BaseClaimMessenger {
    error Refused();

    uint256 public amount;
    bytes32 public recipient;
    bool public refuse;

    function setRefuse() public {
        refuse = true;
    }

    function depositForBurn(
        uint256 quantity,
        uint32 domain,
        bytes32 receiver,
        address token,
        bytes32 destinationCaller,
        uint256 maxFee,
        uint32 finality
    ) public {
        if (refuse) revert Refused();
        require(domain == 0 && token == BASE_USDC && destinationCaller == bytes32(0) && maxFee == 0 && finality == 2000);
        amount += quantity;
        recipient = receiver;
        require(BaseClaimUSDC(token).transferFrom(msg.sender, address(this), quantity));
    }
}

contract ThreeFBaseManagerTest is Test {
    address private _account;
    address private _alias;
    address private _manager;
    address private _request;

    function setUp() public {
        _account = makeAddr("ethereum-account");
        unchecked {
            _alias = address(uint160(_account) + OP_STACK_ALIAS_OFFSET);
        }
        _manager = address(new ThreeFBaseManager(_account));
        _request = address(new BaseClaimRequest(BASE_USDC));
        vm.etch(BASE_USDC, address(new BaseClaimUSDC()).code);
        vm.etch(BASE_THREE_F_REQUESTS_FACTORY, address(new BaseClaimRequests(_request)).code);
        vm.etch(BASE_CCTP_TOKEN_MESSENGER, address(new BaseClaimMessenger()).code);
    }

    function testFuzz_ClaimBridgesOnlyNewUSDC(uint96 idle, uint96 proceeds) public {
        vm.assume(proceeds > 0);
        BaseClaimUSDC(BASE_USDC).mint(_manager, idle);
        BaseClaimRequest(_request).setProceeds(proceeds);
        vm.prank(_alias);
        ThreeFBaseManager(_manager).claimAndBridge(_request);

        assertEq(BaseClaimUSDC(BASE_USDC).balanceOf(_manager), idle);
        assertEq(BaseClaimUSDC(BASE_USDC).allowance(_manager, BASE_CCTP_TOKEN_MESSENGER), 0);
        assertEq(BaseClaimMessenger(BASE_CCTP_TOKEN_MESSENGER).amount(), proceeds);
        assertEq(BaseClaimMessenger(BASE_CCTP_TOKEN_MESSENGER).recipient(), bytes32(uint256(uint160(_account))));
        assertEq(BaseClaimRequest(_request).proceeds(), 0);

        vm.prank(_alias);
        ThreeFBaseManager(_manager).claimAndBridge(_request);
        assertEq(BaseClaimMessenger(BASE_CCTP_TOKEN_MESSENGER).amount(), proceeds);
    }

    function test_FailedBridgeRollsBackClaim() public {
        BaseClaimUSDC(BASE_USDC).mint(_manager, 500e6);
        BaseClaimRequest(_request).setProceeds(120e6);
        BaseClaimMessenger(BASE_CCTP_TOKEN_MESSENGER).setRefuse();

        vm.expectRevert(BaseClaimMessenger.Refused.selector);
        vm.prank(_alias);
        ThreeFBaseManager(_manager).claimAndBridge(_request);

        assertEq(BaseClaimRequest(_request).proceeds(), 120e6);
        assertEq(BaseClaimUSDC(BASE_USDC).balanceOf(_manager), 500e6);
        assertEq(BaseClaimUSDC(BASE_USDC).allowance(_manager, BASE_CCTP_TOKEN_MESSENGER), 0);
    }

    function test_RejectsUnauthorizedCallerAndUnregisteredOrNonUSDCRequests() public {
        vm.expectRevert(IThreeFBaseManager.Unauthorized.selector);
        ThreeFBaseManager(_manager).claimAndBridge(_request);

        vm.expectRevert(IThreeFBaseManager.InvalidRequest.selector);
        vm.prank(_alias);
        ThreeFBaseManager(_manager).claimAndBridge(makeAddr("unregistered"));

        address other = address(new BaseClaimRequest(makeAddr("other token")));
        vm.etch(BASE_THREE_F_REQUESTS_FACTORY, address(new BaseClaimRequests(other)).code);
        vm.expectRevert(IThreeFBaseManager.InvalidRequest.selector);
        vm.prank(_alias);
        ThreeFBaseManager(_manager).claimAndBridge(other);
    }
}
