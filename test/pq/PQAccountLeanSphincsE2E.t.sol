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

/// @notice End to end: a UserOp signed with a real leanSPHINCS signature goes through the real
///         EntryPoint into PQAccount. The signature was produced offline by the upstream Python
///         signer over the userOpHash this deterministic setup yields (see E2EFixture). If the
///         setup changes, the hash changes and test_userOpHash_matches_fixture says so first.
contract PQAccountLeanSphincsE2ETest is Test {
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

    function _op() internal view returns (PackedUserOperation memory op) {
        op.sender = address(account);
        op.nonce = 0;
        op.callData = abi.encodeCall(PQAccount.execute, (recipient, 0.25 ether, ""));
        op.accountGasLimits = bytes32((uint256(1_000_000) << 128) | uint256(200_000));
        op.preVerificationGas = 50_000;
        op.gasFees = bytes32((uint256(1 gwei) << 128) | uint256(1 gwei));
    }

    function _handle(PackedUserOperation memory op) internal returns (uint256 gasUsed) {
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.prank(bundler, bundler);
        uint256 g = gasleft();
        entryPoint.handleOps(ops, payable(bundler));
        gasUsed = g - gasleft();
    }

    function test_userOpHash_matches_fixture() public view {
        bytes32 h = entryPoint.getUserOpHash(_op());
        console2.log("userOpHash:");
        console2.logBytes32(h);
        assertEq(h, E2EFixture.USER_OP_HASH, "setup drifted: re-sign the fixture for this hash");
    }

    function test_realSignature_executesTransfer() public {
        PackedUserOperation memory op = _op();
        op.signature = E2EFixture.blob();
        uint256 gasUsed = _handle(op);
        assertEq(recipient.balance, 0.25 ether);
        console2.log("handleOps gas (test-frame measured):", gasUsed);
        console2.log("signature blob bytes:", op.signature.length);
        console2.log("handleOps calldata bytes:", abi.encodeCall(entryPoint.handleOps, (_wrap(op), payable(bundler))).length);
    }

    function test_tamperedSignature_rejected() public {
        PackedUserOperation memory op = _op();
        bytes memory sig = E2EFixture.blob();
        sig[100] = bytes1(uint8(sig[100]) ^ 1);
        op.signature = sig;
        bytes32 h = entryPoint.getUserOpHash(op);
        vm.prank(address(entryPoint));
        assertEq(account.validateUserOp(op, h, 0), 1);
    }

    function test_signatureForOtherOp_rejected() public {
        PackedUserOperation memory op = _op();
        op.callData = abi.encodeCall(PQAccount.execute, (recipient, 0.26 ether, ""));
        op.signature = E2EFixture.blob();
        bytes32 h = entryPoint.getUserOpHash(op);
        vm.prank(address(entryPoint));
        assertEq(account.validateUserOp(op, h, 0), 1);
    }

    function _wrap(PackedUserOperation memory op) internal pure returns (PackedUserOperation[] memory ops) {
        ops = new PackedUserOperation[](1);
        ops[0] = op;
    }
}
