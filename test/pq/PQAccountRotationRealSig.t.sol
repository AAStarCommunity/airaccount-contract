// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {Test, console2} from "forge-std/Test.sol";
import {EntryPoint} from "@account-abstraction/core/EntryPoint.sol";
import {PackedUserOperation} from "@account-abstraction/interfaces/PackedUserOperation.sol";
import {PQAccount} from "../../src/pq/PQAccount.sol";
import {PQAccountFactory} from "../../src/pq/PQAccountFactory.sol";
import {PQSharedGuard} from "../../src/pq/PQSharedGuard.sol";
import {LeanSphincs} from "../../src/pq/vendor/LeanSphincs.sol";
import {LeanSphincsKeyVerifier} from "../../src/pq/LeanSphincsKeyVerifier.sol";
import {E2EFixture} from "./fixtures/E2EFixture.sol";
import {RotationFixture} from "./fixtures/RotationFixture.sol";

/// @notice Root key rotation with real leanSPHINCS signatures, end to end through the real
///         EntryPoint: key A proposes (UserOp), key B proves possession, the timelock passes,
///         then key B signs a transfer and key A's signature over the same op is rejected.
///         Signatures were produced offline by the upstream Python signer (see RotationFixture).
///         If the deterministic setup drifts, test_hashes_match_fixture fails first.
contract PQAccountRotationRealSigTest is Test {
    EntryPoint internal entryPoint;
    PQAccount internal account;
    address internal bundler = makeAddr("bundler");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        entryPoint = new EntryPoint();
        // The shared guard must exist before the implementation (its address is a constructor
        // argument). Deploy it from a different address so THIS test contract's CREATE nonce
        // sequence — which the offline-signed fixture hashes depend on — is unchanged.
        vm.prank(makeAddr("guardDeployer"));
        PQSharedGuard sharedGuard = new PQSharedGuard();
        PQAccount impl = new PQAccount(address(entryPoint), address(sharedGuard));
        PQAccountFactory factory = new PQAccountFactory(address(impl), address(entryPoint));
        LeanSphincsKeyVerifier adapter = new LeanSphincsKeyVerifier(address(new LeanSphincs()));
        account = PQAccount(payable(factory.createAccount(address(adapter), E2EFixture.KEY_ID, 1 ether, 0.1 ether, 7)));
        vm.deal(address(account), 10 ether);
    }

    function _op(uint256 nonce, bytes memory callData) internal view returns (PackedUserOperation memory op) {
        op.sender = address(account);
        op.nonce = nonce;
        op.callData = callData;
        op.accountGasLimits = bytes32((uint256(1_000_000) << 128) | uint256(200_000));
        op.preVerificationGas = 50_000;
        op.gasFees = bytes32((uint256(1 gwei) << 128) | uint256(1 gwei));
    }

    function _proposeOp() internal view returns (PackedUserOperation memory) {
        bytes memory inner = abi.encodeCall(PQAccount.proposeRootKeyRotation, (RotationFixture.KEY_ID_B));
        return _op(0, abi.encodeCall(PQAccount.execute, (address(account), 0, inner)));
    }

    function _postOp() internal view returns (PackedUserOperation memory) {
        return _op(1, abi.encodeCall(PQAccount.execute, (recipient, 0.25 ether, "")));
    }

    function _handle(PackedUserOperation memory op) internal {
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.prank(bundler, bundler);
        entryPoint.handleOps(ops, payable(bundler));
    }

    /// @dev Recomputes the three signed messages without any signature.
    function test_hashes_match_fixture() public {
        bytes32 proposeHash = entryPoint.getUserOpHash(_proposeOp());
        bytes32 postHash = entryPoint.getUserOpHash(_postOp());
        vm.prank(address(account));
        account.proposeRootKeyRotation(RotationFixture.KEY_ID_B);
        bytes32 digest = account.rotationDigest();
        console2.log("proposeOpHash / rotationDigest / postOpHash:");
        console2.logBytes32(proposeHash);
        console2.logBytes32(digest);
        console2.logBytes32(postHash);
        assertEq(proposeHash, RotationFixture.PROPOSE_OP_HASH, "setup drifted: re-sign the fixture");
        assertEq(digest, RotationFixture.ROTATION_DIGEST, "setup drifted: re-sign the fixture");
        assertEq(postHash, RotationFixture.POST_OP_HASH, "setup drifted: re-sign the fixture");
    }

    function test_realSignatures_fullRotation() public {
        // 1. Key A proposes the rotation through a real UserOp (self-call).
        PackedUserOperation memory propose = _proposeOp();
        propose.signature = RotationFixture.proposeSigA();
        _handle(propose);
        assertTrue(account.rotationPending(), "proposal must be pending");
        assertEq(account.pendingKeyId(), RotationFixture.KEY_ID_B);
        assertEq(account.rotationDigest(), RotationFixture.ROTATION_DIGEST);

        // 2. Possession proof. A real signature by the OLD key over the same digest is not a proof.
        vm.expectRevert(PQAccount.InvalidPossessionProof.selector);
        account.confirmRootKeyRotation(RotationFixture.digestSigA());
        uint256 g = gasleft();
        account.confirmRootKeyRotation(RotationFixture.proofSigB());
        console2.log("confirmRootKeyRotation gas (test-frame measured):", g - gasleft());
        assertTrue(account.rotationConfirmed());

        // 3. Timelock, then anyone executes.
        vm.expectRevert(
            abi.encodeWithSelector(PQAccount.RotationTimelockNotExpired.selector, block.timestamp + 2 days)
        );
        account.executeRootKeyRotation();
        vm.warp(block.timestamp + 2 days + 1);
        account.executeRootKeyRotation();
        assertEq(account.rootKeyId(), RotationFixture.KEY_ID_B);

        // 4. Same op, two real signatures: the old key is rejected, the new key executes.
        PackedUserOperation memory post = _postOp();
        bytes32 postHash = entryPoint.getUserOpHash(post);
        post.signature = RotationFixture.postSigA();
        vm.prank(address(entryPoint));
        assertEq(account.validateUserOp(post, postHash, 0), 1, "old key must be rejected after rotation");
        post.signature = RotationFixture.postSigB();
        _handle(post);
        assertEq(recipient.balance, 0.25 ether);
    }

    /// @dev Control: before any rotation the old key's signature over the post op is valid as a
    ///      signature (wrong nonce aside), so step 4's rejection is caused by the rotation.
    function test_control_oldKeySignatureIsGenuine() public {
        PackedUserOperation memory post = _postOp();
        bytes32 postHash = entryPoint.getUserOpHash(post);
        post.signature = RotationFixture.postSigA();
        vm.prank(address(entryPoint));
        assertEq(account.validateUserOp(post, postHash, 0), 0);
    }
}
