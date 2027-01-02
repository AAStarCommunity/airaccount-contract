// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

/// @title PQSharedGuard — one ETH daily-limit guard shared by many PQAccount clones
/// @notice A5 scheme A experiment: instead of every account deploying its own AAStarGlobalGuard
///         in initialize() (687,600 gas of code deposit), all accounts register in this single
///         contract. Every write is keyed by msg.sender, so an account can only ever modify
///         or consume its own bucket (all data is publicly readable, as on any chain); there is no
///         owner, no admin and no upgrade path.
/// @dev ETH daily limit only (token limits are out of scope for the prototype). The metering
///      logic mirrors AAStarGlobalGuard exactly: same day bucket (block.timestamp / 1 days),
///      same revert conditions, dailyLimit 0 means unlimited, the limit can only decrease and
///      never below minDailyLimit.
///      One deliberate difference: decreaseDailyLimit rejects 0. Note that AAStarGlobalGuard's constructor applies NO
///      validation to the ETH dailyLimit/minDailyLimit values (only to token configs), so
///      register() mirrors that: the two values are stored as given.
contract PQSharedGuard {
    /// @notice Per-account ETH limit configuration.
    struct AccountConfig {
        uint256 dailyLimit; // ETH daily spending limit in wei (0 = unlimited)
        uint256 minDailyLimit; // absolute floor for decreaseDailyLimit (0 = no floor)
        bool registered; // set once by register(); a zero dailyLimit is valid, so the flag is explicit
    }

    /// @dev account => config
    mapping(address => AccountConfig) private _configs;

    /// @dev account => day number => ETH spent
    mapping(address => mapping(uint256 => uint256)) private _dailySpent;

    // ─── Events ─────────────────────────────────────────────────

    event Registered(address indexed account, uint256 dailyLimit, uint256 minDailyLimit);
    event SpendRecorded(address indexed account, uint256 indexed day, uint256 amount, uint256 totalSpent);
    event DailyLimitDecreased(address indexed account, uint256 oldLimit, uint256 newLimit);

    // ─── Errors ─────────────────────────────────────────────────
    // CanOnlyDecreaseLimit / BelowMinDailyLimit / DailyLimitExceeded mirror AAStarGlobalGuard's
    // declarations (same names and parameter types), so the revert selectors are identical.

    error NotRegistered();
    error AlreadyRegistered();
    error CanOnlyDecreaseLimit(uint256 current, uint256 requested);
    error BelowMinDailyLimit(uint256 requested, uint256 minimum);
    error ZeroDailyLimit();
    error DailyLimitExceeded(uint256 requested, uint256 remaining);

    // ─── Registration ───────────────────────────────────────────

    /// @notice Register msg.sender with its ETH daily-limit config. Callable once per address.
    /// @dev Mirrors the parameter handling AAStarGlobalGuard's constructor applies to these two
    ///      values: none — both are stored as given (0 dailyLimit = unlimited, 0 minDailyLimit =
    ///      no floor).
    function register(uint256 _dailyLimit, uint256 _minDailyLimit) external {
        AccountConfig storage cfg = _configs[msg.sender];
        if (cfg.registered) revert AlreadyRegistered();
        cfg.registered = true;
        cfg.dailyLimit = _dailyLimit;
        cfg.minDailyLimit = _minDailyLimit;
        emit Registered(msg.sender, _dailyLimit, _minDailyLimit);
    }

    // ─── ETH Guard Checks (msg.sender's own bucket only) ────────

    /// @notice Record an ETH spend by msg.sender and enforce its daily limit.
    /// @dev Same checks and revert semantics as AAStarGlobalGuard.recordSpend, plus a
    ///      NotRegistered revert for callers that never registered.
    function recordSpend(uint256 value) external returns (bool) {
        AccountConfig storage cfg = _configs[msg.sender];
        if (!cfg.registered) revert NotRegistered();
        uint256 limit = cfg.dailyLimit;
        if (limit > 0 && value > 0) {
            uint256 today = block.timestamp / 1 days;
            uint256 spent = _dailySpent[msg.sender][today];
            uint256 remaining = limit > spent ? limit - spent : 0;
            if (value > remaining) {
                revert DailyLimitExceeded(value, remaining);
            }
            _dailySpent[msg.sender][today] = spent + value;
            emit SpendRecorded(msg.sender, today, value, spent + value);
        }
        return true;
    }

    /// @notice Decrease msg.sender's ETH daily limit. Can NEVER increase. Cannot go below
    ///         minDailyLimit, and can never become 0 (0 means unlimited). Otherwise the same
    ///         rules and check order as AAStarGlobalGuard.decreaseDailyLimit.
    function decreaseDailyLimit(uint256 newLimit) external {
        AccountConfig storage cfg = _configs[msg.sender];
        if (!cfg.registered) revert NotRegistered();
        uint256 current = cfg.dailyLimit;
        if (newLimit >= current) {
            revert CanOnlyDecreaseLimit(current, newLimit);
        }
        uint256 minimum = cfg.minDailyLimit;
        if (newLimit < minimum) {
            revert BelowMinDailyLimit(newLimit, minimum);
        }
        // 0 is the "unlimited" sentinel. Without this check an account registered with
        // minDailyLimit == 0 could "decrease" a finite limit to 0 and remove it entirely.
        // The lowest reachable limit is therefore 1 wei. (Deliberate difference from
        // AAStarGlobalGuard, which accepts 0 here.)
        if (newLimit == 0) revert ZeroDailyLimit();
        cfg.dailyLimit = newLimit;
        emit DailyLimitDecreased(msg.sender, current, newLimit);
    }

    // ─── Views (read-only; any address may be queried) ──────────

    function isRegistered(address account) external view returns (bool) {
        return _configs[account].registered;
    }

    /// @dev Unregistered accounts read as dailyLimit 0, i.e. "unlimited" — same as a registered
    ///      account configured with 0.
    function dailyLimit(address account) external view returns (uint256) {
        return _configs[account].dailyLimit;
    }

    function minDailyLimit(address account) external view returns (uint256) {
        return _configs[account].minDailyLimit;
    }

    function todaySpent(address account) external view returns (uint256) {
        return _dailySpent[account][block.timestamp / 1 days];
    }

    function remainingDailyAllowance(address account) external view returns (uint256) {
        uint256 limit = _configs[account].dailyLimit;
        if (limit == 0) return type(uint256).max;
        uint256 spent = _dailySpent[account][block.timestamp / 1 days];
        return limit > spent ? limit - spent : 0;
    }
}
