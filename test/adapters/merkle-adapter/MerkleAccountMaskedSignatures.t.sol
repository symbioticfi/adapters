// SPDX-License-Identifier: MIT
pragma solidity ^0.8.12;

import {CapabilityTestBase} from "./CapabilityTestBase.sol";

import {ActionMasker} from "src/contracts/merkle-adapter/libraries/ActionMasker.sol";

import {IMerkleAccount} from "src/interfaces/merkle-adapter/IMerkleAccount.sol";
import {
    OP_ADD,
    OP_CALL,
    OP_EQUAL,
    OP_LESS_OR_EQUAL,
    OP_READ,
    SRC_INPUT,
    SRC_RESULT
} from "src/interfaces/merkle-adapter/IRecipes.sol";

import {IERC1271} from "@openzeppelin/contracts/interfaces/IERC1271.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {LibZip} from "solady/utils/LibZip.sol";

import {Token} from "test/mocks/Token.sol";

contract MerkleAccountMaskedSignaturesTest is CapabilityTestBase {
    bytes4 internal constant PREFIX = bytes4(keccak256("MerkleAccount.MaskedSignature.v1"));
    bytes4 internal constant INVALID = 0xffffffff;
    bytes32 internal constant POLICY_TYPEHASH = keccak256("MaskedSignaturePolicy(bytes32 action,bytes32 checksHash)");
    bytes32 internal constant AUTHORIZATION_TYPEHASH =
        keccak256("MaskedSignatureAuthorization(bytes32 policy,bytes32 signDataHash)");
    bytes32 internal constant DOMAIN_TYPEHASH = keccak256("EIP712Domain(uint256 chainId,address verifyingContract)");
    uint256 internal constant KEEPER_KEY = 0x111;

    struct Proof {
        bytes32 domainSeparator;
        bytes buffer;
        IMerkleAccount.Hash[] plan;
        bytes dataMask;
        bytes[] queries;
        bytes[] checks;
        bytes32[] proof;
        bytes authorization;
    }

    uint256 internal _bond = 25e6;

    function setUp() public {
        _deployAdapter(address(new Token("asset")));
    }

    function requiredBond() external view returns (uint256) {
        return _bond;
    }

    function currentTime() external view returns (uint256) {
        return block.timestamp;
    }

    function test_MaskedQuoteValidatesReadOnlyWithinIrisSignatureLimit() public {
        Proof memory proof = _quoteProof();
        bytes32 leaf = _policy(proof);
        bytes32 sibling = keccak256("another allowed action");
        bytes32 root = leaf < sibling ? keccak256(bytes.concat(leaf, sibling)) : keccak256(bytes.concat(sibling, leaf));
        roots.setRoot(account, root);
        IMerkleAccount(account).acceptRoot(root);
        IMerkleAccount(account).grantRole(leaf, vm.addr(KEEPER_KEY));
        proof.proof = new bytes32[](1);
        proof.proof[0] = sibling;
        bytes memory signature = _sign(proof, KEEPER_KEY);
        bytes32 digest = _digest(proof);

        assertLe(signature.length, 4096);
        assertFalse(IMerkleAccount(account).signatures(digest));
        assertEq(IMerkleAccount(account).isValidSignature(digest, signature), IERC1271.isValidSignature.selector);
        assertFalse(IMerkleAccount(account).signatures(digest));
        assertEq(IMerkleAccount(account).isValidSignature(digest, ""), INVALID);

        _writeWord(proof.buffer, 8, 9000e6);
        assertEq(
            IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)),
            IERC1271.isValidSignature.selector
        );
        proof.proof[0] = bytes32(0);
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _encode(proof)), INVALID);
    }

    function test_UsesSameNestedHashPlanAsSign() public {
        Proof memory proof = _quoteProof();
        proof.plan = new IMerkleAccount.Hash[](2);
        proof.plan[0] = IMerkleAccount.Hash({offset: 0, length: 64, destination: 0});
        proof.plan[1] = IMerkleAccount.Hash({offset: 0, length: proof.buffer.length, destination: 0});
        proof.dataMask = bytes.concat(proof.dataMask, new bytes(96));
        _publish(_policy(proof), vm.addr(KEEPER_KEY));
        bytes memory signature = _sign(proof, KEEPER_KEY);

        bytes memory collapsed = abi.encodePacked(proof.buffer);
        uint256 nestedHash = uint256(keccak256(abi.encode(keccak256("Quote"), uint256(0))));
        _writeWord(collapsed, 0, nestedHash);
        bytes32 digest = MessageHashUtils.toTypedDataHash(proof.domainSeparator, keccak256(collapsed));
        assertFalse(IMerkleAccount(account).signatures(digest));
        assertEq(IMerkleAccount(account).isValidSignature(digest, signature), IERC1271.isValidSignature.selector);

        vm.prank(account);
        IMerkleAccount(account).sign(proof.domainSeparator, proof.buffer, proof.plan);
        assertTrue(IMerkleAccount(account).signatures(digest));
    }

    function test_CannotChangeMaskedWordsAfterSigning() public {
        Proof memory proof = _quoteProof();
        _publish(_policy(proof), vm.addr(KEEPER_KEY));
        bytes memory signature = _sign(proof, KEEPER_KEY);
        bytes32 digest = _digest(proof);
        _writeWord(proof.buffer, 8, 9000e6);

        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _encode(proof)), INVALID);
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), signature), INVALID);
        assertEq(IMerkleAccount(account).isValidSignature(digest, _encode(proof)), INVALID);
    }

    function test_RejectsEvenSignedWordsOutsidePolicy() public {
        Proof memory proof = _quoteProof();
        _publish(_policy(proof), vm.addr(KEEPER_KEY));
        _writeWord(proof.buffer, 8, 11_000e6);
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);

        proof = _quoteProof();
        _writeWord(proof.buffer, 3, uint160(address(0x8888)));
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);

        proof = _quoteProof();
        proof.dataMask[132] = 0xff;
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);

        proof = _quoteProof();
        _bond += 1;
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);
    }

    function test_RequiresActiveRootAndScopedRoleOnThisChain() public {
        Proof memory proof = _quoteProof();
        bytes32 leaf = _policy(proof);
        _publish(leaf, vm.addr(KEEPER_KEY));
        bytes memory signature = _sign(proof, KEEPER_KEY);
        bytes32 digest = _digest(proof);
        assertEq(IMerkleAccount(account).isValidSignature(digest, _sign(proof, 0x222)), INVALID);

        uint256 chainId = block.chainid;
        vm.chainId(chainId + 1);
        assertEq(IMerkleAccount(account).isValidSignature(digest, signature), INVALID);
        vm.chainId(chainId);

        IMerkleAccount(account).revokeRole(leaf, vm.addr(KEEPER_KEY));
        assertEq(IMerkleAccount(account).isValidSignature(digest, signature), INVALID);
        IMerkleAccount(account).grantRole(leaf, vm.addr(KEEPER_KEY));
        IMerkleAccount(account).acceptRoot(bytes32(0));
        assertEq(IMerkleAccount(account).isValidSignature(digest, signature), INVALID);
    }

    function test_LegacySignRoleDoesNotEnableMaskedSignatures() public {
        Proof memory proof = _quoteProof();
        _publish(ActionMasker.mask(account, 0, _signData(proof), proof.dataMask), vm.addr(KEEPER_KEY));
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);
    }

    function test_PolicyRejectsWriteInstructionsAndMalformedWitnesses() public {
        Proof memory proof = _quoteProof();
        proof.checks[0] = abi.encodePacked(
            OP_CALL, abi.encode(address(this), abi.encodeCall(this.currentTime, ()), new uint256[](0))
        );
        _publish(_policy(proof), vm.addr(KEEPER_KEY));
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), _sign(proof, KEEPER_KEY)), INVALID);
        assertEq(IMerkleAccount(account).isValidSignature(_digest(proof), bytes.concat(PREFIX, hex"0000")), INVALID);
    }

    function _quoteProof() internal view returns (Proof memory proof) {
        uint256[20] memory words;
        words[0] = uint256(keccak256("Quote"));
        words[2] = uint160(account);
        words[3] = uint160(address(0x1111));
        words[8] = 10_000e6;
        words[9] = 0.03e18;
        words[10] = 7 days;
        words[13] = _bond;
        words[17] = block.timestamp + 120;
        words[18] = 1;
        proof.domainSeparator = keccak256(abi.encode(DOMAIN_TYPEHASH, block.chainid, address(0x2222)));
        proof.buffer = abi.encode(words);
        proof.plan = new IMerkleAccount.Hash[](1);
        proof.plan[0] = IMerkleAccount.Hash({offset: 0, length: proof.buffer.length, destination: 0});
        proof.dataMask = new bytes(_signData(proof).length);
        for (uint256 word = 8; word <= 10; ++word) {
            _writeWordAt(proof.dataMask, 132 + word * 32, type(uint256).max);
        }
        _writeWordAt(proof.dataMask, 132 + 13 * 32, type(uint256).max);
        _writeWordAt(proof.dataMask, 132 + 17 * 32, type(uint256).max);
        _writeWordAt(proof.dataMask, 132 + 18 * 32, type(uint256).max);

        proof.queries = new bytes[](2);
        proof.queries[0] =
            abi.encode(address(this), abi.encodeCall(this.requiredBond, ()), new uint256[](0), uint256(0));
        proof.queries[1] = abi.encode(address(this), abi.encodeCall(this.currentTime, ()), new uint256[](0), uint256(0));
        proof.checks = new bytes[](8);
        proof.checks[0] = abi.encodePacked(OP_LESS_OR_EQUAL, abi.encode(_input(8), 10_000e6));
        proof.checks[1] = abi.encodePacked(OP_LESS_OR_EQUAL, abi.encode(0.03e18, _input(9)));
        proof.checks[2] = abi.encodePacked(OP_LESS_OR_EQUAL, abi.encode(_input(10), 7 days));
        proof.checks[3] = abi.encodePacked(OP_READ, abi.encode(uint256(0)));
        proof.checks[4] = abi.encodePacked(OP_EQUAL, abi.encode(_input(13), _result(3)));
        proof.checks[5] = abi.encodePacked(OP_READ, abi.encode(uint256(1)));
        proof.checks[6] = abi.encodePacked(OP_ADD, abi.encode(_result(5), uint256(120)));
        proof.checks[7] = abi.encodePacked(OP_LESS_OR_EQUAL, abi.encode(_input(17), _result(6)));
    }

    function _publish(bytes32 leaf, address keeper) internal {
        roots.setRoot(account, leaf);
        IMerkleAccount(account).acceptRoot(leaf);
        IMerkleAccount(account).grantRole(leaf, keeper);
    }

    function _policy(Proof memory proof) internal view returns (bytes32) {
        bytes32 action = ActionMasker.mask(account, 0, _signData(proof), proof.dataMask);
        bytes32 checksHash = keccak256(abi.encode(proof.queries, proof.checks));
        return keccak256(bytes.concat(keccak256(abi.encode(POLICY_TYPEHASH, action, checksHash))));
    }

    function _sign(Proof memory proof, uint256 key) internal view returns (bytes memory) {
        bytes32 domain = keccak256(abi.encode(DOMAIN_TYPEHASH, block.chainid, account));
        bytes32 structHash = keccak256(abi.encode(AUTHORIZATION_TYPEHASH, _policy(proof), keccak256(_signData(proof))));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, MessageHashUtils.toTypedDataHash(domain, structHash));
        proof.authorization = abi.encodePacked(r, s, v);
        return _encode(proof);
    }

    function _signData(Proof memory proof) internal pure returns (bytes memory) {
        return abi.encodeCall(IMerkleAccount.sign, (proof.domainSeparator, proof.buffer, proof.plan));
    }

    function _digest(Proof memory proof) internal pure returns (bytes32) {
        return MessageHashUtils.toTypedDataHash(proof.domainSeparator, keccak256(proof.buffer));
    }

    function _encode(Proof memory proof) internal pure returns (bytes memory) {
        return bytes.concat(PREFIX, LibZip.cdCompress(abi.encode(proof)));
    }

    function _input(uint256 word) internal pure returns (uint256) {
        return (uint256(SRC_INPUT) << 216) | word;
    }

    function _result(uint256 step) internal pure returns (uint256) {
        return (uint256(SRC_RESULT) << 216) | step;
    }

    function _writeWord(bytes memory data, uint256 word, uint256 value) internal pure {
        _writeWordAt(data, word * 32, value);
    }

    function _writeWordAt(bytes memory data, uint256 offset, uint256 value) internal pure {
        assembly ("memory-safe") {
            mstore(add(add(data, 32), offset), value)
        }
    }
}
