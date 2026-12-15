// SPDX-License-Identifier: MIT OR Apache-2.0
pragma solidity ^0.8.33;

import {IKeyVerifier} from "./IKeyVerifier.sol";
import {LeanSphincs} from "./vendor/LeanSphincs.sol";

/// @title LeanSphincsKeyVerifier
/// @notice Stateless IKeyVerifier for the vendored leanSPHINCS verifier.
///
/// Public key, as `sphincs.keygen` returns it (`test/pq/upstream/sphincs.py`): 36 bytes,
/// `P || root`, each half 18 bytes. `keyId` is `keccak256` of those 36 bytes.
///
/// Signature blob, exactly 5682 bytes:
///   [0, 36)     public key `P || root`
///   [36, 5682)  leanSPHINCS signature (5646 bytes; the `sig` argument of `LeanSphincs.verify`)
///
/// Message. Upstream signs a 36-byte message: `m0` is bytes 0..31 and `m1` is bytes 32..35
/// left-aligned in a word (`LeanSphincs.sol`). This adapter embeds the 32-byte account `hash`
/// as that message with a zero tail: `m0 = hash`, `m1 = 0`. The map is injective, and it is
/// the encoding upstream already requires (the four message bytes live at the top of `m1`;
/// the low 28 bytes must be zero or the signature is rejected).
///
/// Domain separation stays inside the verifier. The message digest is
/// `keccak256(R || P || root || 0x00 || 40 || context || m)` with
/// `context = "leanSPHINCS:n18:h5.5.18:k16a10w16v36T340"` (`sphincs.py` `FRAME`,
/// `LeanSphincs.sol` digest block). A second tag in the four tail bytes would be a different
/// message from the one upstream defines, so it is not added.
///
/// `nextKey` is always zero: leanSPHINCS is stateless. Malformed blobs return `(false, 0)`
/// and do not revert. The constructor rejects a verifier address that has no code.
contract LeanSphincsKeyVerifier is IKeyVerifier {
    /// @notice The verifier address had no code at construction.
    error EmptyVerifier();

    /// @dev Upstream public key `P || root` (`sphincs.N * 2`).
    uint256 internal constant PK_LEN = 36;
    /// @dev `LeanSphincs.verify` rejects any other signature length.
    uint256 internal constant SIG_LEN = 5646;
    /// @dev Low 14 bytes of a `bytes32` that holds an 18-byte hash value.
    uint256 private constant LOW14 = (1 << 112) - 1;

    LeanSphincs public immutable verifier;

    constructor(address verifier_) {
        if (verifier_.code.length == 0) revert EmptyVerifier();
        verifier = LeanSphincs(verifier_);
    }

    /// @inheritdoc IKeyVerifier
    function verify(bytes32 keyId, bytes32 hash, bytes calldata sig) external view returns (bool ok, bytes32 nextKey) {
        if (sig.length != PK_LEN + SIG_LEN) return (false, bytes32(0));
        if (keccak256(sig[:PK_LEN]) != keyId) return (false, bytes32(0));

        bytes32 P;
        bytes32 root;
        assembly {
            // 18-byte halves are left-aligned. `calldataload` also pulls the next 14 bytes; clear them.
            P := and(calldataload(sig.offset), not(LOW14))
            root := and(calldataload(add(sig.offset, 18)), not(LOW14))
        }

        // `m1 = 0` is bytes 32..35 of the message, left-aligned. A revert from the verifier
        // (it returns false for a bad signature; ABI failure is the remaining case) becomes
        // `(false, 0)`. Out-of-gas is not caught.
        try verifier.verify(P, root, hash, bytes32(0), sig[PK_LEN:]) returns (bool good) {
            return (good, bytes32(0));
        } catch {
            return (false, bytes32(0));
        }
    }
}
