// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {Test, console2} from "forge-std/Test.sol";
import {EntryPoint} from "@account-abstraction/core/EntryPoint.sol";
import {PackedUserOperation} from "@account-abstraction/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "@account-abstraction/interfaces/IEntryPoint.sol";
import {IStakeManager} from "@account-abstraction/interfaces/IStakeManager.sol";
import {PQAccount} from "../../src/pq/PQAccount.sol";
import {PQAccountFactory} from "../../src/pq/PQAccountFactory.sol";
import {PQSharedGuard} from "../../src/pq/PQSharedGuard.sol";
import {MockKeyVerifier} from "./mocks/MockKeyVerifier.sol";

contract PQAccountTest is Test {
    EntryPoint public entryPoint;
    PQAccount public impl;
    PQAccountFactory public factory;
    PQSharedGuard public sharedGuard;
    MockKeyVerifier public verifier;
    PQAccount public account;

    bytes32 public keyId = keccak256("pq-root-key-1");
    bytes32 public keyId2 = keccak256("pq-root-key-2");
    uint256 public constant DAILY_LIMIT = 1 ether;
    uint256 public constant MIN_DAILY_LIMIT = 0.1 ether;
    uint256 public constant SALT = 42;

    address public bundler = makeAddr("bundler");
    address public attacker = makeAddr("attacker");

    function setUp() public {
        entryPoint = new EntryPoint();
        sharedGuard = new PQSharedGuard();
        impl = new PQAccount(address(entryPoint), address(sharedGuard));
        factory = new PQAccountFactory(address(impl), address(entryPoint));
        verifier = new MockKeyVerifier();
        account = PQAccount(payable(factory.createAccount(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT)));
        vm.deal(address(account), 10 ether);
    }

    // ─── Helpers ──────────────────────────────────────────────────────

    /// @dev Build a UserOp whose signature is abi.encode(useKeyId, userOpHash) — accepted by the
    ///      MockKeyVerifier iff useKeyId == account.rootKeyId().
    function _userOp(bytes memory callData, bytes32 useKeyId) internal view returns (PackedUserOperation memory op) {
        op.sender = address(account);
        op.nonce = entryPoint.getNonce(address(account), 0);
        op.initCode = "";
        op.callData = callData;
        op.accountGasLimits = bytes32((uint256(1_000_000) << 128) | uint256(1_000_000));
        op.preVerificationGas = 50_000;
        op.gasFees = bytes32((uint256(1 gwei) << 128) | uint256(1 gwei));
        op.paymasterAndData = "";
        op.signature = abi.encode(useKeyId, entryPoint.getUserOpHash(op));
    }

    /// @dev Submit one op through the REAL EntryPoint. The EntryPoint's nonReentrant requires
    ///      tx.origin == msg.sender with no code, so prank + txOrigin an EOA bundler.
    function _handleOps(PackedUserOperation memory op) internal {
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.prank(bundler, bundler); // msg.sender == tx.origin == EOA (EntryPoint nonReentrant)
        entryPoint.handleOps(ops, payable(bundler));
    }

    /// @dev Call validateUserOp directly as the EntryPoint (assertion-style: must NOT revert).
    function _validateAsEntryPoint(PackedUserOperation memory op) internal returns (uint256) {
        bytes32 hash = entryPoint.getUserOpHash(op); // compute BEFORE prank: prank binds to the next call
        vm.prank(address(entryPoint));
        return account.validateUserOp(op, hash, 0);
    }

    // ─── Valid / invalid UserOps ─────────────────────────────────────

    function test_handleOps_validUserOp_executesTransfer() public {
        address recipient = makeAddr("recipient");
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (recipient, 0.5 ether, "")), keyId);
        uint256 before = recipient.balance;
        _handleOps(op);
        assertEq(recipient.balance - before, 0.5 ether, "transfer should execute via EntryPoint.handleOps");
    }

    function test_validateUserOp_wrongSignature_returns1() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        op.signature = abi.encode(keyId, bytes32(uint256(0xdead))); // wrong hash binding
        assertEq(_validateAsEntryPoint(op), 1, "wrong signature must return SIG_VALIDATION_FAILED, not revert");
    }

    /// @dev Bundlers estimate gas with a dummy signature. The account must still pay its prefund,
    ///      so the EntryPoint reports the signature failure (AA24) instead of AA21.
    function test_handleOps_wrongSignature_failsWithAA24_notAA21() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        op.signature = abi.encode(keyId, bytes32(uint256(0xdead)));
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        vm.prank(bundler, bundler);
        vm.expectRevert(abi.encodeWithSelector(IEntryPoint.FailedOp.selector, 0, "AA24 signature error"));
        entryPoint.handleOps(ops, payable(bundler));
    }

    function test_validateUserOp_wrongKey_returns1() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId2);
        assertEq(_validateAsEntryPoint(op), 1, "wrong key id must return SIG_VALIDATION_FAILED, not revert");
    }

    function test_validateUserOp_revertingVerifier_returns1() public {
        verifier.setForcedRevert(true);
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        assertEq(_validateAsEntryPoint(op), 1, "reverting verifier must return SIG_VALIDATION_FAILED, not revert");
        verifier.setForcedRevert(false);
    }

    function test_validateUserOp_onlyEntryPoint() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        bytes32 hash = entryPoint.getUserOpHash(op);
        vm.prank(attacker);
        vm.expectRevert(PQAccount.NotEntryPoint.selector);
        account.validateUserOp(op, hash, 0);
    }

    // ─── validateUserOp prefund payment (direct call as EntryPoint) ───

    /// @dev With a VALID signature and non-zero missingAccountFunds, validateUserOp returns 0
    ///      and the EntryPoint's balance increases by exactly that amount.
    function test_validateUserOp_validSig_paysPrefund_returns0() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        bytes32 hash = entryPoint.getUserOpHash(op);
        uint256 missing = 0.3 ether;
        uint256 epBalanceBefore = address(entryPoint).balance;
        vm.prank(address(entryPoint));
        uint256 result = account.validateUserOp(op, hash, missing);
        assertEq(result, 0, "valid signature must return 0");
        assertEq(
            address(entryPoint).balance - epBalanceBefore,
            missing,
            "EntryPoint balance must increase by exactly missingAccountFunds"
        );
    }

    /// @dev With an INVALID signature and non-zero missingAccountFunds, validateUserOp returns 1
    ///      and the amount is STILL paid (so bundler gas estimation works).
    function test_validateUserOp_invalidSig_paysPrefund_returns1() public {
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        op.signature = abi.encode(keyId, bytes32(uint256(0xdead))); // invalid
        bytes32 hash = entryPoint.getUserOpHash(op);
        uint256 missing = 0.3 ether;
        uint256 epBalanceBefore = address(entryPoint).balance;
        vm.prank(address(entryPoint));
        uint256 result = account.validateUserOp(op, hash, missing);
        assertEq(result, 1, "invalid signature must return SIG_VALIDATION_FAILED");
        assertEq(
            address(entryPoint).balance - epBalanceBefore,
            missing,
            "prefund must be paid even when the signature is invalid"
        );
    }

    // ─── Access control on direct external calls ──────────────────────

    function test_execute_directCall_reverts() public {
        vm.prank(attacker);
        vm.expectRevert(PQAccount.NotEntryPoint.selector);
        account.execute(makeAddr("r"), 0, "");
    }

    function test_executeBatch_directCall_reverts() public {
        address[] memory d = new address[](1);
        uint256[] memory v = new uint256[](1);
        bytes[] memory f = new bytes[](1);
        d[0] = makeAddr("r");
        vm.prank(attacker);
        vm.expectRevert(PQAccount.NotEntryPoint.selector);
        account.executeBatch(d, v, f);
    }

    function test_adminFunctions_directCall_reverts() public {
        vm.startPrank(attacker);
        vm.expectRevert(PQAccount.NotSelf.selector);
        account.proposeRootKeyRotation(keyId2);
        vm.expectRevert(PQAccount.NotSelf.selector);
        account.cancelRootKeyRotation();
        vm.expectRevert(PQAccount.NotSelf.selector);
        account.withdrawDepositTo(payable(attacker), 1);
        vm.expectRevert(PQAccount.NotSelf.selector);
        account.guardDecreaseDailyLimit(0.5 ether);
        vm.stopPrank();
    }

    function test_executeRootKeyRotation_callableByAnyone_noPendingReverts() public {
        // Not admin-gated: an arbitrary caller reaches the state check (NoPendingRotation),
        // not an access-control revert.
        vm.prank(attacker);
        vm.expectRevert(PQAccount.NoPendingRotation.selector);
        account.executeRootKeyRotation();
    }

    // ─── EntryPoint as call destination is forbidden ──────────────────

    /// @dev Direct call as the EntryPoint: exact selector check.
    function test_execute_entryPointTarget_reverts_direct() public {
        vm.prank(address(entryPoint));
        vm.expectRevert(PQAccount.EntryPointTargetForbidden.selector);
        account.execute(address(entryPoint), 0, "");
    }

    function test_executeBatch_entryPointTarget_reverts_direct() public {
        address[] memory d = new address[](1);
        uint256[] memory v = new uint256[](1);
        bytes[] memory f = new bytes[](1);
        d[0] = address(entryPoint);
        vm.prank(address(entryPoint));
        vm.expectRevert(PQAccount.EntryPointTargetForbidden.selector);
        account.executeBatch(d, v, f);
    }

    /// @dev Through the real EntryPoint: execute(entryPoint, 0, withdrawTo(thief, x)) must not
    ///      move the deposit. The inner call reverts, so handleOps reports a failed op but does
    ///      not itself revert; we assert on balances/state.
    function test_execute_entryPointWithdrawTo_viaHandleOps_noDepositMovement() public {
        // Give the account an EntryPoint deposit.
        vm.deal(address(this), 2 ether);
        account.addDeposit{value: 2 ether}();
        uint256 depositBefore = account.getDeposit();
        assertEq(depositBefore, 2 ether);

        address thief = makeAddr("thief");
        uint256 x = 1 ether;
        bytes memory inner = abi.encodeCall(IStakeManager.withdrawTo, (payable(thief), x));
        PackedUserOperation memory op =
            _userOp(abi.encodeCall(PQAccount.execute, (address(entryPoint), 0, inner)), keyId);

        // handleOps catches the inner revert and emits UserOperationRevertReason; it does not revert.
        _handleOps(op);

        assertEq(thief.balance, 0, "thief must receive nothing");
        uint256 depositAfter = account.getDeposit();
        // The deposit may drop by gas costs, but must NOT be reduced by x (the withdrawal amount).
        assertLt(depositBefore - depositAfter, x, "deposit must not be reduced by the withdrawal amount x");
        assertGe(depositAfter, depositBefore - 0.01 ether, "only gas-sized reduction is acceptable");
    }

    /// @dev Same attack via executeBatch.
    function test_executeBatch_entryPointWithdrawTo_viaHandleOps_noDepositMovement() public {
        vm.deal(address(this), 2 ether);
        account.addDeposit{value: 2 ether}();
        uint256 depositBefore = account.getDeposit();
        assertEq(depositBefore, 2 ether);

        address thief = makeAddr("thief");
        uint256 x = 1 ether;
        bytes memory inner = abi.encodeCall(IStakeManager.withdrawTo, (payable(thief), x));

        address[] memory dests = new address[](1);
        uint256[] memory values = new uint256[](1);
        bytes[] memory funcs = new bytes[](1);
        dests[0] = address(entryPoint);
        values[0] = 0;
        funcs[0] = inner;

        PackedUserOperation memory op =
            _userOp(abi.encodeCall(PQAccount.executeBatch, (dests, values, funcs)), keyId);
        _handleOps(op);

        assertEq(thief.balance, 0, "thief must receive nothing");
        uint256 depositAfter = account.getDeposit();
        // The deposit may drop by gas costs, but must NOT be reduced by x (the withdrawal amount).
        assertLt(depositBefore - depositAfter, x, "deposit must not be reduced by the withdrawal amount x");
        assertGe(depositAfter, depositBefore - 0.01 ether, "only gas-sized reduction is acceptable");
    }

    // ─── Self-call admin path via UserOp ──────────────────────────────

    function test_selfCall_proposeRootKeyRotation_viaUserOp() public {
        bytes memory inner = abi.encodeCall(PQAccount.proposeRootKeyRotation, (keyId2));
        PackedUserOperation memory op =
            _userOp(abi.encodeCall(PQAccount.execute, (address(account), 0, inner)), keyId);
        _handleOps(op);
        assertTrue(account.rotationPending(), "proposal should be pending after self-call UserOp");
        assertFalse(account.rotationConfirmed());
        assertEq(account.pendingKeyId(), keyId2);
        assertEq(account.rotationProposedAt(), block.timestamp);
    }

    // ─── Root key rotation ────────────────────────────────────────────

    function _proposeSelf(bytes32 newKeyId) internal {
        vm.prank(address(account));
        account.proposeRootKeyRotation(newKeyId);
    }

    /// @dev Possession proof accepted by the MockKeyVerifier: abi.encode(keyId, digest).
    function _confirm(bytes32 signingKeyId) internal {
        account.confirmRootKeyRotation(abi.encode(signingKeyId, account.rotationDigest()));
    }

    function test_rotation_beforeTimelock_reverts() public {
        _proposeSelf(keyId2);
        _confirm(keyId2);
        vm.prank(attacker);
        vm.expectRevert(
            abi.encodeWithSelector(PQAccount.RotationTimelockNotExpired.selector, block.timestamp + 2 days)
        );
        account.executeRootKeyRotation();
    }

    function test_rotation_afterTimelock_oldKeyRejected_newKeyWorks() public {
        address verifierBefore = account.rootVerifier();
        _proposeSelf(keyId2);
        bytes memory proof = abi.encode(keyId2, account.rotationDigest());
        vm.prank(attacker); // anyone may relay the possession proof
        account.confirmRootKeyRotation(proof);
        vm.warp(block.timestamp + 2 days + 1);
        vm.prank(attacker); // anyone may execute after the timelock
        account.executeRootKeyRotation();
        assertFalse(account.rotationPending());
        assertFalse(account.rotationConfirmed());
        assertEq(account.rootVerifier(), verifierBefore, "verifier is fixed");
        assertEq(account.rootKeyId(), keyId2);

        // Old key id no longer validates.
        PackedUserOperation memory opOld = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        assertEq(_validateAsEntryPoint(opOld), 1, "old key id must be rejected after rotation");
        // New key id validates.
        PackedUserOperation memory opNew = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId2);
        assertEq(_validateAsEntryPoint(opNew), 0, "new key id must validate after rotation");
    }

    function test_rotation_unconfirmed_cannotExecute() public {
        _proposeSelf(keyId2);
        vm.warp(block.timestamp + 2 days + 1);
        vm.expectRevert(PQAccount.RotationNotConfirmed.selector);
        account.executeRootKeyRotation();
        assertEq(account.rootKeyId(), keyId, "root key unchanged");
    }

    function test_rotation_confirm_rejectsWrongProof() public {
        vm.expectRevert(PQAccount.NoPendingRotation.selector);
        account.confirmRootKeyRotation(abi.encode(keyId2, bytes32(0)));

        _proposeSelf(keyId2);
        // Signed by the OLD key: not a proof for the pending key.
        bytes32 digest = account.rotationDigest();
        vm.expectRevert(PQAccount.InvalidPossessionProof.selector);
        account.confirmRootKeyRotation(abi.encode(keyId, digest));
        // Pending key, wrong digest.
        vm.expectRevert(PQAccount.InvalidPossessionProof.selector);
        account.confirmRootKeyRotation(abi.encode(keyId2, keccak256("other")));
        // Verifier answers with a non-zero nextKey: rejected.
        verifier.setNextKeyToReturn(keccak256("next"));
        vm.expectRevert(PQAccount.InvalidPossessionProof.selector);
        account.confirmRootKeyRotation(abi.encode(keyId2, digest));
        verifier.setNextKeyToReturn(bytes32(0));

        _confirm(keyId2);
        vm.expectRevert(PQAccount.RotationAlreadyConfirmed.selector);
        account.confirmRootKeyRotation(abi.encode(keyId2, digest));
    }

    function test_rotation_proofFromCancelledProposal_notReusable() public {
        _proposeSelf(keyId2);
        bytes memory oldProof = abi.encode(keyId2, account.rotationDigest());
        vm.prank(address(account));
        account.cancelRootKeyRotation();
        vm.warp(block.timestamp + 1 hours);
        _proposeSelf(keyId2);
        vm.expectRevert(PQAccount.InvalidPossessionProof.selector);
        account.confirmRootKeyRotation(oldProof);
    }

    function test_rotation_cancel_thenExecuteReverts() public {
        _proposeSelf(keyId2);
        _confirm(keyId2);
        vm.prank(address(account));
        account.cancelRootKeyRotation();
        assertFalse(account.rotationPending());
        assertFalse(account.rotationConfirmed());
        vm.warp(block.timestamp + 3 days);
        vm.prank(attacker);
        vm.expectRevert(PQAccount.NoPendingRotation.selector);
        account.executeRootKeyRotation();
    }

    function test_secondProposalWhilePending_reverts() public {
        _proposeSelf(keyId2);
        vm.prank(address(account));
        vm.expectRevert(PQAccount.RotationAlreadyPending.selector);
        account.proposeRootKeyRotation(keccak256("pq-root-key-3"));
    }

    function test_proposeRootKeyRotation_rejectsZeroKeyId() public {
        vm.prank(address(account));
        vm.expectRevert(PQAccount.ZeroKeyId.selector);
        account.proposeRootKeyRotation(bytes32(0));
    }

    // ─── One-time keys (nextKey) are rejected in this version ─────────

    function test_nextKey_nonZero_failsValidation_rootKeyUnchanged() public {
        verifier.setNextKeyToReturn(keyId2);
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (makeAddr("r"), 0, "")), keyId);
        assertEq(_validateAsEntryPoint(op), 1, "non-zero nextKey must fail validation");
        assertEq(account.rootKeyId(), keyId, "rootKeyId must not move");
    }

    // ─── Daily limit via guard ────────────────────────────────────────

    function test_dailyLimit_aboveLimitReverts_withinLimitPasses() public {
        address recipient = makeAddr("recipient");
        vm.prank(address(entryPoint));
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 2 ether, 1 ether)
        );
        account.execute(recipient, 2 ether, "");

        vm.prank(address(entryPoint));
        account.execute(recipient, 0.5 ether, "");
        assertEq(recipient.balance, 0.5 ether, "within-limit transfer should pass");
    }

    function test_guardDecreaseDailyLimit_selfCall() public {
        vm.prank(address(account));
        account.guardDecreaseDailyLimit(0.5 ether);
        assertEq(account.guard().dailyLimit(address(account)), 0.5 ether);

        // Below the floor reverts.
        vm.prank(address(account));
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.BelowMinDailyLimit.selector, 0.05 ether, MIN_DAILY_LIMIT)
        );
        account.guardDecreaseDailyLimit(0.05 ether);

        // After tightening, a 0.6 ether transfer exceeds the new limit.
        vm.prank(address(entryPoint));
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 0.6 ether, 0.5 ether)
        );
        account.execute(makeAddr("r"), 0.6 ether, "");
    }

    // ─── executeBatch through the real EntryPoint ─────────────────────

    /// @dev Two value transfers whose sum is within the daily limit: both arrive and
    ///      guard.todaySpent(account) equals the sum.
    function test_executeBatch_withinLimit_bothArrive_todaySpentEqualsSum() public {
        address r1 = makeAddr("r1");
        address r2 = makeAddr("r2");
        uint256 v1 = 0.3 ether;
        uint256 v2 = 0.4 ether;

        address[] memory dests = new address[](2);
        uint256[] memory values = new uint256[](2);
        bytes[] memory funcs = new bytes[](2);
        dests[0] = r1;
        dests[1] = r2;
        values[0] = v1;
        values[1] = v2;
        funcs[0] = "";
        funcs[1] = "";

        PackedUserOperation memory op =
            _userOp(abi.encodeCall(PQAccount.executeBatch, (dests, values, funcs)), keyId);
        _handleOps(op);

        assertEq(r1.balance, v1, "first recipient must receive v1");
        assertEq(r2.balance, v2, "second recipient must receive v2");
        assertEq(sharedGuard.todaySpent(address(account)), v1 + v2, "todaySpent must equal the sum");
    }

    /// @dev A batch whose cumulative value exceeds the limit: the inner call reverts, so NEITHER
    ///      recipient receives anything and todaySpent is unchanged. handleOps itself does not
    ///      revert (the EntryPoint catches the inner failure); we assert on balances/state.
    function test_executeBatch_cumulativeOverLimit_neitherArrives_todaySpentUnchanged() public {
        address r1 = makeAddr("r1");
        address r2 = makeAddr("r2");
        // 0.6 + 0.6 = 1.2 ether > 1 ether daily limit. The second recordSpend reverts,
        // which reverts the whole executeBatch, so the first transfer is rolled back too.
        uint256 v1 = 0.6 ether;
        uint256 v2 = 0.6 ether;

        address[] memory dests = new address[](2);
        uint256[] memory values = new uint256[](2);
        bytes[] memory funcs = new bytes[](2);
        dests[0] = r1;
        dests[1] = r2;
        values[0] = v1;
        values[1] = v2;
        funcs[0] = "";
        funcs[1] = "";

        uint256 spentBefore = sharedGuard.todaySpent(address(account));

        PackedUserOperation memory op =
            _userOp(abi.encodeCall(PQAccount.executeBatch, (dests, values, funcs)), keyId);
        _handleOps(op); // does not revert; the inner executeBatch revert is caught by the EntryPoint

        assertEq(r1.balance, 0, "first recipient must receive nothing (batch reverted)");
        assertEq(r2.balance, 0, "second recipient must receive nothing");
        assertEq(sharedGuard.todaySpent(address(account)), spentBefore, "todaySpent must be unchanged");
    }

    // ─── withdrawDepositTo is metered ─────────────────────────────────

    function test_withdrawDepositTo_selfCall() public {
        vm.deal(address(this), 1 ether);
        account.addDeposit{value: 1 ether}();
        assertEq(account.getDeposit(), 1 ether);

        address to = makeAddr("to");
        vm.prank(address(account));
        account.withdrawDepositTo(payable(to), 0.4 ether);
        assertEq(to.balance, 0.4 ether);
        assertEq(account.getDeposit(), 0.6 ether);
    }

    /// @dev Within the limit: succeeds and todaySpent increases by the amount.
    function test_withdrawDepositTo_withinLimit_todaySpentIncreases() public {
        vm.deal(address(this), 2 ether);
        account.addDeposit{value: 2 ether}();

        address to = makeAddr("to");
        uint256 amount = 0.3 ether;
        uint256 spentBefore = sharedGuard.todaySpent(address(account));

        vm.prank(address(account));
        account.withdrawDepositTo(payable(to), amount);

        assertEq(to.balance, amount, "recipient must receive the withdrawn amount");
        assertEq(
            sharedGuard.todaySpent(address(account)),
            spentBefore + amount,
            "todaySpent must increase by the withdrawn amount"
        );
    }

    /// @dev Above the remaining limit: reverts with DailyLimitExceeded (exact args).
    function test_withdrawDepositTo_aboveLimit_revertsDailyLimitExceeded() public {
        vm.deal(address(this), 2 ether);
        account.addDeposit{value: 2 ether}();

        // Spend 0.8 ether of the 1 ether daily limit first, leaving 0.2 ether.
        vm.prank(address(entryPoint));
        account.execute(makeAddr("r"), 0.8 ether, "");
        uint256 remaining = sharedGuard.remainingDailyAllowance(address(account));
        assertEq(remaining, 0.2 ether);

        address to = makeAddr("to");
        vm.prank(address(account));
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 0.5 ether, 0.2 ether)
        );
        account.withdrawDepositTo(payable(to), 0.5 ether);

        assertEq(to.balance, 0, "nothing must be withdrawn");
        assertEq(account.getDeposit(), 2 ether, "deposit must be unchanged");
    }

    // ─── Factory ──────────────────────────────────────────────────────

    function test_factory_getAddressMatches_andIdempotent() public {
        address predicted = factory.getAddress(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);
        assertEq(predicted, address(account), "getAddress must match the deployed account");
        assertGt(predicted.code.length, 0, "account must have code");

        address again = factory.createAccount(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);
        assertEq(again, address(account), "second createAccount must return the same address");
    }

    function test_factory_differentKeyId_givesDifferentAddress() public {
        address other = factory.getAddress(address(verifier), keyId2, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);
        assertTrue(other != address(account), "different keyId must give a different address");
        address otherLimit = factory.getAddress(address(verifier), keyId, 2 ether, MIN_DAILY_LIMIT, SALT);
        assertTrue(otherLimit != address(account), "different dailyLimit must give a different address");
    }

    /// @dev Changing EACH of verifier, keyId, dailyLimit, minDailyLimit, salt individually
    ///      changes the derived address.
    function test_factory_getAddress_eachArgChangesAddress() public {
        address base = factory.getAddress(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);

        address otherVerifier = factory.getAddress(attacker, keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);
        assertTrue(otherVerifier != base, "different verifier must change the address");

        address otherKeyId = factory.getAddress(address(verifier), keyId2, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT);
        assertTrue(otherKeyId != base, "different keyId must change the address");

        address otherDaily = factory.getAddress(address(verifier), keyId, 2 ether, MIN_DAILY_LIMIT, SALT);
        assertTrue(otherDaily != base, "different dailyLimit must change the address");

        address otherMin = factory.getAddress(address(verifier), keyId, DAILY_LIMIT, 0.2 ether, SALT);
        assertTrue(otherMin != base, "different minDailyLimit must change the address");

        address otherSalt = factory.getAddress(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, SALT + 1);
        assertTrue(otherSalt != base, "different salt must change the address");
    }

    function test_factory_createAccount_rejectsInvalidKeyRef() public {
        vm.expectRevert(PQAccount.ZeroVerifier.selector);
        factory.createAccount(address(0), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, 1);
        vm.expectRevert(PQAccount.VerifierHasNoCode.selector);
        factory.createAccount(attacker, keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, 2);
        vm.expectRevert(PQAccount.ZeroKeyId.selector);
        factory.createAccount(address(verifier), bytes32(0), DAILY_LIMIT, MIN_DAILY_LIMIT, 3);
    }

    /// @dev Constructor reverts ImplementationRequired for an implementation address without code.
    function test_factory_constructor_revertsWhenImplementationHasNoCode() public {
        vm.expectRevert(PQAccountFactory.ImplementationRequired.selector);
        new PQAccountFactory(attacker, address(entryPoint)); // attacker is an EOA: no code
    }

    /// @dev Constructor reverts EntryPointMismatch when the implementation's entryPoint differs.
    function test_factory_constructor_revertsOnEntryPointMismatch() public {
        EntryPoint otherEntryPoint = new EntryPoint();
        PQSharedGuard g = new PQSharedGuard();
        PQAccount otherImpl = new PQAccount(address(otherEntryPoint), address(g));
        vm.expectRevert(PQAccountFactory.EntryPointMismatch.selector);
        new PQAccountFactory(address(otherImpl), address(entryPoint)); // wrong entryPoint
    }

    function test_initialize_onlyOnce() public {
        vm.expectRevert(PQAccount.AlreadyInitialized.selector);
        account.initialize(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT);
    }

    // ─── Gas / size report ────────────────────────────────────────────

    function test_gasReport_handleOps_and_runtimeSize() public {
        address recipient = makeAddr("recipient");
        PackedUserOperation memory op = _userOp(abi.encodeCall(PQAccount.execute, (recipient, 0.1 ether, "")), keyId);

        uint256 g0 = gasleft();
        _handleOps(op);
        uint256 used = g0 - gasleft();

        console2.log("PQAccount: one full handleOps (mock verifier, 0.1 ETH transfer) gas:", used);
        console2.log("PQAccount implementation runtime size (bytes):", address(impl).code.length);

        // Account creation: clone + initialize, which registers the account in the shared
        // PQSharedGuard (A5 scheme A) instead of deploying a dedicated AAStarGlobalGuard.
        // ERC-7562 caps verificationGasLimit below 500,000, and creation through initCode counts
        // as verification gas.
        g0 = gasleft();
        address created = factory.createAccount(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, 777);
        used = g0 - gasleft();
        console2.log("PQAccountFactory.createAccount (clone + shared-guard registration) gas:", used);
        console2.log("PQSharedGuard runtime size (bytes):", address(PQAccount(payable(created)).guard()).code.length);
        assertEq(recipient.balance, 0.1 ether);
    }
}
