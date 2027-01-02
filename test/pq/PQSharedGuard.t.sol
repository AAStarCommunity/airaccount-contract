// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {Test, console2} from "forge-std/Test.sol";
import {EntryPoint} from "@account-abstraction/core/EntryPoint.sol";
import {PQAccount} from "../../src/pq/PQAccount.sol";
import {PQAccountFactory} from "../../src/pq/PQAccountFactory.sol";
import {PQSharedGuard} from "../../src/pq/PQSharedGuard.sol";
import {MockKeyVerifier} from "./mocks/MockKeyVerifier.sol";

/// @notice Unit tests for PQSharedGuard (A5 scheme A: one guard shared by all accounts), plus
///         the account-creation gas measurement for the shared-guard arrangement.
contract PQSharedGuardTest is Test {
    PQSharedGuard public guard;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    uint256 public constant DAILY_LIMIT = 1 ether;
    uint256 public constant MIN_DAILY_LIMIT = 0.1 ether;

    function setUp() public {
        guard = new PQSharedGuard();
    }

    // ─── Registration ────────────────────────────────────────────────

    function test_register_onceOnly() public {
        assertFalse(guard.isRegistered(alice));

        vm.prank(alice);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);
        assertTrue(guard.isRegistered(alice));
        assertEq(guard.dailyLimit(alice), DAILY_LIMIT);
        assertEq(guard.minDailyLimit(alice), MIN_DAILY_LIMIT);

        vm.prank(alice);
        vm.expectRevert(PQSharedGuard.AlreadyRegistered.selector);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);
    }

    function test_unregisteredCaller_reverts() public {
        vm.prank(alice);
        vm.expectRevert(PQSharedGuard.NotRegistered.selector);
        guard.recordSpend(1 ether);

        vm.prank(alice);
        vm.expectRevert(PQSharedGuard.NotRegistered.selector);
        guard.decreaseDailyLimit(0.5 ether);
    }

    // ─── Bucket isolation ────────────────────────────────────────────

    function test_twoAccounts_independentBuckets() public {
        vm.prank(alice);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);
        vm.prank(bob);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);

        vm.prank(alice);
        guard.recordSpend(0.6 ether);
        assertEq(guard.todaySpent(alice), 0.6 ether);
        assertEq(guard.todaySpent(bob), 0, "spending in one account must not change the other");
        assertEq(guard.remainingDailyAllowance(alice), 0.4 ether);
        assertEq(guard.remainingDailyAllowance(bob), DAILY_LIMIT);

        vm.prank(bob);
        guard.recordSpend(0.4 ether);
        assertEq(guard.todaySpent(alice), 0.6 ether, "alice's bucket unchanged by bob's spend");
        assertEq(guard.todaySpent(bob), 0.4 ether);

        // alice tightening her own limit must not touch bob's.
        vm.prank(alice);
        guard.decreaseDailyLimit(0.5 ether);
        assertEq(guard.dailyLimit(alice), 0.5 ether);
        assertEq(guard.dailyLimit(bob), DAILY_LIMIT, "bob's limit unchanged by alice's decrease");
    }

    // ─── Limit enforcement ───────────────────────────────────────────

    function test_overLimit_reverts() public {
        vm.prank(alice);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);

        vm.prank(alice);
        guard.recordSpend(0.6 ether);

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 0.5 ether, 0.4 ether)
        );
        guard.recordSpend(0.5 ether);

        // Exactly the remaining allowance passes.
        vm.prank(alice);
        guard.recordSpend(0.4 ether);
        assertEq(guard.todaySpent(alice), DAILY_LIMIT);
        assertEq(guard.remainingDailyAllowance(alice), 0);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 1 wei, 0));
        guard.recordSpend(1 wei);
    }

    function test_zeroDailyLimit_isUnlimited_likeOriginal() public {
        vm.prank(alice);
        guard.register(0, 0);

        // dailyLimit 0 = unlimited: spend passes and nothing is metered (same as the original).
        vm.prank(alice);
        guard.recordSpend(100 ether);
        assertEq(guard.todaySpent(alice), 0);
        assertEq(guard.remainingDailyAllowance(alice), type(uint256).max);

        // ...and the limit can never be set afterwards (newLimit >= 0 always reverts first).
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(PQSharedGuard.CanOnlyDecreaseLimit.selector, 0, 1 ether));
        guard.decreaseDailyLimit(1 ether);
    }

    function test_dayRollover_resets() public {
        vm.prank(alice);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);

        vm.prank(alice);
        guard.recordSpend(0.9 ether);
        assertEq(guard.todaySpent(alice), 0.9 ether);

        vm.warp(block.timestamp + 1 days);
        assertEq(guard.todaySpent(alice), 0, "new day bucket starts empty");
        assertEq(guard.remainingDailyAllowance(alice), DAILY_LIMIT);

        // Would revert if the previous day's spend still counted.
        vm.prank(alice);
        guard.recordSpend(0.9 ether);
        assertEq(guard.todaySpent(alice), 0.9 ether);
    }

    // ─── decreaseDailyLimit rules ────────────────────────────────────

    /// @dev With minDailyLimit == 0, decreasing to 0 used to turn a finite limit into "unlimited".
    function test_decreaseDailyLimit_toZero_reverts_andLimitStays() public {
        address acct = makeAddr("noFloor");
        vm.deal(acct, 10 ether);
        vm.startPrank(acct);
        guard.register(1 ether, 0);
        vm.expectRevert(PQSharedGuard.ZeroDailyLimit.selector);
        guard.decreaseDailyLimit(0);
        assertEq(guard.dailyLimit(acct), 1 ether, "limit must be unchanged");
        guard.decreaseDailyLimit(1); // lowest reachable value
        assertEq(guard.dailyLimit(acct), 1);
        vm.expectRevert(abi.encodeWithSelector(PQSharedGuard.DailyLimitExceeded.selector, 2, 1));
        guard.recordSpend(2);
        vm.stopPrank();
    }

    /// @dev Check order: with a non-zero floor, 0 is rejected by the floor check first.
    function test_decreaseDailyLimit_toZero_withFloor_revertsBelowMin() public {
        address acct = makeAddr("withFloor");
        vm.startPrank(acct);
        guard.register(1 ether, 0.1 ether);
        vm.expectRevert(abi.encodeWithSelector(PQSharedGuard.BelowMinDailyLimit.selector, 0, 0.1 ether));
        guard.decreaseDailyLimit(0);
        vm.stopPrank();
    }

    function test_decreaseDailyLimit_rules() public {
        vm.prank(alice);
        guard.register(DAILY_LIMIT, MIN_DAILY_LIMIT);

        // Increase reverts.
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.CanOnlyDecreaseLimit.selector, DAILY_LIMIT, 2 ether)
        );
        guard.decreaseDailyLimit(2 ether);

        // Same value reverts.
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.CanOnlyDecreaseLimit.selector, DAILY_LIMIT, DAILY_LIMIT)
        );
        guard.decreaseDailyLimit(DAILY_LIMIT);

        // Below the floor reverts.
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.BelowMinDailyLimit.selector, 0.05 ether, MIN_DAILY_LIMIT)
        );
        guard.decreaseDailyLimit(0.05 ether);

        // Valid decrease.
        vm.prank(alice);
        guard.decreaseDailyLimit(0.5 ether);
        assertEq(guard.dailyLimit(alice), 0.5 ether);

        // Down to exactly the floor is allowed.
        vm.prank(alice);
        guard.decreaseDailyLimit(MIN_DAILY_LIMIT);
        assertEq(guard.dailyLimit(alice), MIN_DAILY_LIMIT);

        // Below the floor from the floor reverts (0 < minDailyLimit).
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(PQSharedGuard.BelowMinDailyLimit.selector, 0, MIN_DAILY_LIMIT)
        );
        guard.decreaseDailyLimit(0);
    }

    // ─── Account creation gas (A5 scheme A measurement) ──────────────

    function test_createAccount_gas_sharedGuard() public {
        EntryPoint entryPoint = new EntryPoint();
        PQSharedGuard sharedGuard = new PQSharedGuard();
        PQAccount impl = new PQAccount(address(entryPoint), address(sharedGuard));
        PQAccountFactory factory = new PQAccountFactory(address(impl), address(entryPoint));
        MockKeyVerifier verifier = new MockKeyVerifier();

        bytes32 keyId = keccak256("pq-root-key-gas");
        uint256 salt = 999_001; // fresh salt: a real creation, not the idempotent path

        uint256 g = gasleft();
        address created = factory.createAccount(address(verifier), keyId, DAILY_LIMIT, MIN_DAILY_LIMIT, salt);
        uint256 used = g - gasleft();
        uint256 totalUsed = vm.lastCallGas().gasTotalUsed;
        console2.log("createAccount gas:", used);
        console2.log("createAccount vm.lastCallGas().gasTotalUsed:", totalUsed);

        assertGt(created.code.length, 0, "account must be deployed");
        assertTrue(sharedGuard.isRegistered(created), "initialize must have registered the clone");
        assertEq(sharedGuard.dailyLimit(created), DAILY_LIMIT);
        assertEq(address(PQAccount(payable(created)).guard()), address(sharedGuard));
    }
}
