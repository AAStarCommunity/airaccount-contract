// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

import {IKeyVerifier} from "../../../src/pq/IKeyVerifier.sol";

/// @notice Mock IKeyVerifier for tests: accepts a signature iff sig == abi.encode(keyId, hash).
///         Configurable to revert (simulating a misbehaving verifier) and to return a nextKey
///         (simulating a one-time key scheme).
contract MockKeyVerifier is IKeyVerifier {
    bool public forcedRevert;
    bytes32 public nextKeyToReturn;

    error ForcedRevert();

    function setForcedRevert(bool value) external {
        forcedRevert = value;
    }

    function setNextKeyToReturn(bytes32 nextKey) external {
        nextKeyToReturn = nextKey;
    }

    function verify(bytes32 keyId, bytes32 hash, bytes calldata sig)
        external
        view
        override
        returns (bool ok, bytes32 nextKey)
    {
        if (forcedRevert) revert ForcedRevert();
        if (sig.length == 64 && keccak256(sig) == keccak256(abi.encode(keyId, hash))) {
            return (true, nextKeyToReturn);
        }
        return (false, bytes32(0));
    }
}
