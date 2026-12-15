// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.33;

/// @title IKeyVerifier
/// @notice A signature verifier for one algorithm. The account stores (verifier, keyId) and asks
///         "did this key sign this hash" without knowing the algorithm.
interface IKeyVerifier {
    /// @return ok      true iff `sig` is a valid signature over `hash` by the key identified by `keyId`
    /// @return nextKey for one-time schemes, the id of the key that replaces `keyId` after this
    ///                 signature; bytes32(0) for stateless schemes (the key does not change)
    function verify(bytes32 keyId, bytes32 hash, bytes calldata sig) external view returns (bool ok, bytes32 nextKey);
}
