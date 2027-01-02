// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {PQAccount} from "./PQAccount.sol";

/// @title PQAccountFactory — EIP-1167 clone factory for PQAccount (prototype, never deployed)
/// @notice Deploys minimal-proxy clones of a shared PQAccount implementation and calls initialize().
///         createAccount is deterministic (CREATE2) and idempotent: the salt commits to ALL creation
///         arguments, and re-calling with the same arguments returns the existing address.
contract PQAccountFactory {
    /// @notice Shared implementation all clones point to (deployed separately, injected here).
    address public immutable implementation;

    /// @notice EntryPoint v0.9 used for every created account (baked into the implementation).
    address public immutable entryPoint;

    event AccountCreated(address indexed account, address indexed verifier, bytes32 indexed keyId, uint256 salt);

    error ImplementationRequired();
    error EntryPointMismatch();

    constructor(address _implementation, address _entryPoint) {
        if (_implementation == address(0) || _implementation.code.length == 0) revert ImplementationRequired();
        if (PQAccount(payable(_implementation)).entryPoint() != _entryPoint) revert EntryPointMismatch();
        implementation = _implementation;
        entryPoint = _entryPoint;
    }

    /// @notice Deploy (or return the existing) account for a key reference + guard config.
    /// @param verifier      Root verifier contract (must have code; checked again in initialize)
    /// @param keyId         Root key id inside the verifier (non-zero)
    /// @param dailyLimit    Guard ETH daily spending limit in wei (must be > 0)
    /// @param minDailyLimit Floor for guardDecreaseDailyLimit (must satisfy 0 < min <= daily)
    /// @param salt          User-chosen CREATE2 salt; combined with all other args below
    function createAccount(
        address verifier,
        bytes32 keyId,
        uint256 dailyLimit,
        uint256 minDailyLimit,
        uint256 salt
    ) external returns (address account) {
        bytes32 cloneSalt = _getSalt(verifier, keyId, dailyLimit, minDailyLimit, salt);
        account = Clones.predictDeterministicAddress(implementation, cloneSalt);
        if (account.code.length > 0) {
            return account; // idempotent: already deployed
        }
        account = Clones.cloneDeterministic(implementation, cloneSalt);
        PQAccount(payable(account)).initialize(verifier, keyId, dailyLimit, minDailyLimit);
        emit AccountCreated(account, verifier, keyId, salt);
    }

    /// @notice Counterfactual address for a given creation config — matches createAccount exactly.
    function getAddress(
        address verifier,
        bytes32 keyId,
        uint256 dailyLimit,
        uint256 minDailyLimit,
        uint256 salt
    ) public view returns (address) {
        return Clones.predictDeterministicAddress(implementation, _getSalt(verifier, keyId, dailyLimit, minDailyLimit, salt));
    }

    /// @dev The CREATE2 salt commits to ALL creation arguments, so two different configs can never
    ///      collide on one counterfactual address (no front-running with a weakened config).
    function _getSalt(
        address verifier,
        bytes32 keyId,
        uint256 dailyLimit,
        uint256 minDailyLimit,
        uint256 salt
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked("PQ_ACCOUNT_V1", verifier, keyId, dailyLimit, minDailyLimit, salt));
    }
}
