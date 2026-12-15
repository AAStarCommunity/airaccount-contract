# Upstream leanSPHINCS material

Copied from <https://github.com/ethereum/lean-sphincs> at commit `a6d1db60a25539857124079b45ddc0c08d9fca65`.

Licence: MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE` in this directory).

`LeanSphincs.t.sol.txt` (renamed so Foundry does not compile it; it pins solc 0.8.39), `sphincs.py`, `gen.py`, `scheme.py` and `test_sphincs.py` are the upstream verifier tests, reference signer and cost model. They are inputs. The Solidity verifier itself lives at `src/pq/vendor/LeanSphincs.sol`, with only its pragma relaxed to `^0.8.33`.
