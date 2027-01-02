#!/usr/bin/env python3
"""Sign a 32-byte hash with the prototype's TEST leanSPHINCS key (public fixed seed 0x09 * 32,
standard profile) using the vendored upstream signer. Prints hex of `P || root || sig`.

    python3 -I scripts/pq/a6-sign.py 0x<userOpHash>

Test key only: the seed is public. Key generation takes about two minutes in pure Python.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "test", "pq", "upstream"))
import sphincs  # noqa: E402

h = bytes.fromhex(sys.argv[1].removeprefix("0x"))
assert len(h) == 32
pk, sk = sphincs.keygen(bytes([9]) * 32, sphincs.STANDARD)
m = h + bytes(4)
sig = sphincs.sign(sk, m)
assert sig is not None and sphincs.verify(pk, m, sig)
print((pk + sig).hex())
