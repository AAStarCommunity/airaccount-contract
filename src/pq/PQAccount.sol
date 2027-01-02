// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {PackedUserOperation} from "@account-abstraction/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "@account-abstraction/interfaces/IEntryPoint.sol";
import {PQSharedGuard} from "./PQSharedGuard.sol";
import {IKeyVerifier} from "./IKeyVerifier.sol";

/// @title PQAccount — PROTOTYPE post-quantum ERC-4337 account (experiment, never deployed)
/// @notice The "owner" is a key reference (rootVerifier, rootKeyId) instead of an EOA. There is no
///         owner address anywhere: validateUserOp asks IKeyVerifier(rootVerifier) whether `keyId`
///         signed the userOpHash, so the account stays agnostic of the signature algorithm
///         (leanSPHINCS via LeanSphincsKeyVerifier; any other scheme can sit behind the interface).
/// @dev Targets EntryPoint v0.9 (the version of the lib/account-abstraction submodule the tests run on).
///      The verifier is fixed at initialize(): rotation replaces the key id only; a different
///      algorithm means a new account version.
///      One-time schemes are NOT supported in this version: a verifier answer with
///      nextKey != bytes32(0) is treated as a failed validation, so the root key can only change
///      through the timelocked rotation.
contract PQAccount {
    /// @notice Timelock between proposing and executing a root key rotation.
    uint256 public constant ROTATION_TIMELOCK = 2 days;

    /// @dev ERC-4337 SIG_VALIDATION_FAILED sentinel — the ONLY signature-failure signal.
    uint256 private constant SIG_VALIDATION_FAILED = 1;

    /// @notice EntryPoint (set once in the implementation's constructor; EIP-1167
    ///         clones read the immutable from the implementation's bytecode, so all clones share it).
    address public immutable entryPoint;

    /// @notice The shared ETH daily-limit guard (A5 scheme A experiment). One PQSharedGuard serves
    ///         all clones: it is immutable in the implementation, so every clone's guard()
    ///         returns the same address, and per-account state lives in that contract keyed by
    ///         the account address (msg.sender there). initialize() registers the account
    ///         instead of deploying a dedicated AAStarGlobalGuard.
    PQSharedGuard public immutable guard;

    /// @notice Root key reference: (verifier contract, key id inside that verifier).
    ///         rootVerifier is written once in initialize() and never changes.
    address public rootVerifier;
    bytes32 public rootKeyId;

    // ─── Pending root key rotation ────────────────────────────────────

    bool public rotationPending;
    /// @notice True once the pending key has proven possession (confirmRootKeyRotation).
    bool public rotationConfirmed;
    bytes32 public pendingKeyId;
    uint256 public rotationProposedAt;

    bool private _initialized;

    // ─── Events ───────────────────────────────────────────────────────

    event Initialized(
        address indexed verifier,
        bytes32 indexed keyId,
        address indexed guard,
        uint256 dailyLimit,
        uint256 minDailyLimit
    );
    event RootKeyRotationProposed(bytes32 indexed newKeyId, uint256 executeAfter);
    event RootKeyRotationConfirmed(bytes32 indexed newKeyId);
    event RootKeyRotationCancelled(bytes32 indexed cancelledKeyId);
    event RootKeyRotated(bytes32 indexed oldKeyId, bytes32 indexed newKeyId);
    event DepositWithdrawn(address indexed to, uint256 amount);

    // ─── Errors ───────────────────────────────────────────────────────

    error NotEntryPoint();
    error NotSelf();
    error AlreadyInitialized();
    error ZeroVerifier();
    error ZeroGuard();
    error VerifierHasNoCode();
    error ZeroKeyId();
    error RotationAlreadyPending();
    error NoPendingRotation();
    error RotationTimelockNotExpired(uint256 executeAfter);
    error RotationAlreadyConfirmed();
    error RotationNotConfirmed();
    error InvalidPossessionProof();
    error ArrayLengthMismatch();
    error Reentrancy();
    error EntryPointTargetForbidden();

    // ─── Modifiers ────────────────────────────────────────────────────

    modifier onlyEntryPoint() {
        if (msg.sender != entryPoint) revert NotEntryPoint();
        _;
    }

    /// @dev Admin functions are reachable ONLY through a validated UserOp whose callData targets
    ///      the account itself (execute(account, ...)), i.e. msg.sender == address(this).
    modifier onlySelf() {
        if (msg.sender != address(this)) revert NotSelf();
        _;
    }

    /// @dev Reentrancy guard using transient storage (EIP-1153).
    modifier nonReentrant() {
        assembly {
            if tload(0) {
                mstore(0, 0xab143c06) // Reentrancy() selector
                revert(0x1c, 4)
            }
            tstore(0, 1)
        }
        _;
        assembly {
            tstore(0, 0)
        }
    }

    constructor(address _entryPoint, address _guard) {
        if (_entryPoint == address(0)) revert ZeroVerifier(); // reused: zero address is never valid
        if (_guard == address(0)) revert ZeroGuard();
        entryPoint = _entryPoint;
        guard = PQSharedGuard(_guard);
        // Lock the implementation: only clones (which have their own storage) can be initialized.
        _initialized = true;
    }

    // ─── Initialization ───────────────────────────────────────────────

    /// @notice One-time initializer, called by the factory right after cloning.
    /// @dev Registers this account in the shared guard (msg.sender there is this clone) instead
    ///      of deploying a dedicated AAStarGlobalGuard; the ETH daily-limit behaviour is
    ///      unchanged (token limits are out of scope for this prototype).
    function initialize(address verifier, bytes32 keyId, uint256 dailyLimit, uint256 minDailyLimit) external {
        if (_initialized) revert AlreadyInitialized();
        _initialized = true;
        _checkKeyRef(verifier, keyId);
        rootVerifier = verifier;
        rootKeyId = keyId;
        guard.register(dailyLimit, minDailyLimit);
        emit Initialized(verifier, keyId, address(guard), dailyLimit, minDailyLimit);
    }

    /// @dev A key reference is only usable if the verifier is a deployed contract and the key id
    ///      is non-zero.
    function _checkKeyRef(address verifier, bytes32 keyId) internal view {
        if (verifier == address(0)) revert ZeroVerifier();
        if (verifier.code.length == 0) revert VerifierHasNoCode();
        if (keyId == bytes32(0)) revert ZeroKeyId();
    }

    // ─── ERC-4337 ─────────────────────────────────────────────────────

    /// @notice ERC-4337 validation. Returns 0 on success.
    /// @dev A reverting or non-conforming verifier yields SIG_VALIDATION_FAILED (1), never a
    ///      revert — a validation-phase revert would grief the bundler (ERC-7562).
    function validateUserOp(
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 missingAccountFunds
    ) external onlyEntryPoint returns (uint256 validationData) {
        // nextKey != 0 (a one-time scheme asking to advance the key) is rejected: honouring it
        // would let the root key replace itself instantly and bypass ROTATION_TIMELOCK.
        bool ok = _verify(rootKeyId, userOpHash, userOp.signature);
        // Pay the prefund whether or not the signature is valid. Bundlers estimate gas with a
        // dummy signature; skipping the payment turns that into "AA21 didn't pay prefund"
        // instead of a usable estimate. With a bad signature the EntryPoint reverts the whole
        // handleOps (AA24), so nothing is actually spent.
        if (missingAccountFunds > 0) {
            _payPrefund(missingAccountFunds);
        }
        return ok ? 0 : SIG_VALIDATION_FAILED;
    }

    /// @dev Low-level staticcall to the fixed verifier. Any failure (revert, short or malformed
    ///      returndata) and any non-zero nextKey collapse to false.
    function _verify(bytes32 keyId, bytes32 hash, bytes calldata sig) internal view returns (bool) {
        (bool success, bytes memory ret) = rootVerifier.staticcall(
            abi.encodeWithSelector(IKeyVerifier.verify.selector, keyId, hash, sig)
        );
        if (!success || ret.length != 64) return false;
        (uint256 ok, bytes32 nextKey) = abi.decode(ret, (uint256, bytes32));
        return ok == 1 && nextKey == bytes32(0);
    }

    // ─── Execution (EntryPoint only) ──────────────────────────────────

    /// @notice Execute a single call. Callable ONLY by the EntryPoint.
    /// @dev Every value-bearing call is metered through the guard's daily limit first.
    ///      The EntryPoint itself is forbidden as a destination: EntryPoint.withdrawTo called
    ///      by the account moves the account's deposit to any address with value 0, which the
    ///      guard cannot see.
    function execute(
        address dest,
        uint256 value,
        bytes calldata func
    ) external onlyEntryPoint nonReentrant {
        if (dest == entryPoint) revert EntryPointTargetForbidden();
        if (value > 0) guard.recordSpend(value);
        _call(dest, value, func);
    }

    /// @notice Execute a batch of calls. Callable ONLY by the EntryPoint.
    /// @dev Same EntryPoint-destination prohibition as execute (see there).
    function executeBatch(
        address[] calldata dest,
        uint256[] calldata value,
        bytes[] calldata func
    ) external onlyEntryPoint nonReentrant {
        uint256 len = dest.length;
        if (len != value.length || len != func.length) revert ArrayLengthMismatch();
        PQSharedGuard g = guard;
        for (uint256 i = 0; i < len; i++) {
            if (dest[i] == entryPoint) revert EntryPointTargetForbidden();
            if (value[i] > 0) g.recordSpend(value[i]);
            _call(dest[i], value[i], func[i]);
        }
    }

    // ─── Admin (self-call only, except executeRootKeyRotation) ─────────

    /// @notice Propose a new root key id (same verifier). Only one pending proposal at a time.
    function proposeRootKeyRotation(bytes32 newKeyId) external onlySelf {
        if (rotationPending) revert RotationAlreadyPending();
        if (newKeyId == bytes32(0)) revert ZeroKeyId();
        rotationPending = true;
        pendingKeyId = newKeyId;
        rotationProposedAt = block.timestamp;
        emit RootKeyRotationProposed(newKeyId, block.timestamp + ROTATION_TIMELOCK);
    }

    /// @notice Digest the pending key must sign to prove possession. Bound to chain, account,
    ///         the current and the pending key id, and this proposal's timestamp.
    function rotationDigest() public view returns (bytes32) {
        return keccak256(
            abi.encode(
                keccak256("PQAccount.rootKeyRotation"),
                block.chainid,
                address(this),
                rootKeyId,
                pendingKeyId,
                rotationProposedAt
            )
        );
    }

    /// @notice Prove that the pending key can sign. Callable by ANYONE (the proof is the
    ///         authorisation); sent as its own transaction because a second post-quantum signature
    ///         does not fit next to the root signature in one UserOp (ERC-7562: 8,192 bytes).
    function confirmRootKeyRotation(bytes calldata proof) external {
        if (!rotationPending) revert NoPendingRotation();
        if (rotationConfirmed) revert RotationAlreadyConfirmed();
        if (!_verify(pendingKeyId, rotationDigest(), proof)) revert InvalidPossessionProof();
        rotationConfirmed = true;
        emit RootKeyRotationConfirmed(pendingKeyId);
    }

    // OPEN DESIGN ITEM: who may cancel is undecided. Root-key-only cancel means the timelock gives no protection if the root key itself is compromised.
    function cancelRootKeyRotation() external onlySelf {
        if (!rotationPending) revert NoPendingRotation();
        bytes32 pk = pendingKeyId;
        _clearRotation();
        emit RootKeyRotationCancelled(pk);
    }

    /// @notice Execute a pending, confirmed rotation. Callable by ANYONE, but only after
    ///         ROTATION_TIMELOCK.
    function executeRootKeyRotation() external {
        if (!rotationPending) revert NoPendingRotation();
        uint256 executeAfter = rotationProposedAt + ROTATION_TIMELOCK;
        if (block.timestamp < executeAfter) revert RotationTimelockNotExpired(executeAfter);
        if (!rotationConfirmed) revert RotationNotConfirmed();
        bytes32 oldKeyId = rootKeyId;
        rootKeyId = pendingKeyId;
        _clearRotation();
        emit RootKeyRotated(oldKeyId, rootKeyId);
    }

    /// @notice Withdraw part of the account's EntryPoint deposit. Self-call only.
    /// @dev The amount is metered through the guard's ETH daily limit before withdrawing,
    ///      so a deposit withdrawal counts against the same budget as a direct transfer.
    function withdrawDepositTo(address payable to, uint256 amount) external onlySelf {
        guard.recordSpend(amount);
        IEntryPoint(entryPoint).withdrawTo(to, amount);
        emit DepositWithdrawn(to, amount);
    }

    /// @notice Tighten the account's ETH daily limit in the shared guard (monotonic: can only
    ///         decrease). Self-call only.
    function guardDecreaseDailyLimit(uint256 newLimit) external onlySelf {
        guard.decreaseDailyLimit(newLimit);
    }

    function _clearRotation() internal {
        rotationPending = false;
        rotationConfirmed = false;
        pendingKeyId = bytes32(0);
        rotationProposedAt = 0;
    }

    // ─── EntryPoint deposit helpers ───────────────────────────────────

    function addDeposit() external payable {
        IEntryPoint(entryPoint).depositTo{value: msg.value}(address(this));
    }

    function getDeposit() external view returns (uint256) {
        return IEntryPoint(entryPoint).balanceOf(address(this));
    }

    // ─── Internal ─────────────────────────────────────────────────────

    function _payPrefund(uint256 missingAccountFunds) internal {
        (bool success,) = payable(entryPoint).call{value: missingAccountFunds}("");
        (success);
    }

    function _call(address target, uint256 value, bytes memory data) internal {
        (bool success, bytes memory result) = target.call{value: value}(data);
        if (!success) {
            assembly {
                revert(add(result, 32), mload(result))
            }
        }
    }

    receive() external payable {}
}
