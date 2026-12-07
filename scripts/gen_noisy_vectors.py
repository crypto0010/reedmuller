"""Generate noisy RM test vectors for RTL simulation.

For every message byte mu (all 256), the duplicated RM[384,8,192] codeword is
corrupted with an exact number t of distinct random bit errors:
  * t = 0 and t = 95 (the unique-decoding radius floor((192-1)/2)),
  * two random t in each band: light [1,31], moderate [32,63], heavy [64,95],
  -> 8 vectors per message, 2,048 in total, all within the decoding radius;
plus one vector per message with t uniform in [96,191] (beyond the radius),
where the expected output is the bit-exact reference decoder output (it may
differ from mu), testing tie-breaking / sign conventions under heavy noise.

Outputs (in <outdir>): nv_cw.mem, nv_cw0.mem, nv_cw1.mem (Boolean shares with a
uniform random mask), nv_exp.mem, nv_meta.csv.
Asserts the reference decoder returns mu for every t <= 95.
"""
from __future__ import annotations
import os
import random
import sys

from reedmuller import rm_encode_byte, rm_decode_block

MULT = 3
NBITS = 128 * MULT
RADIUS = (64 * MULT - 1) // 2        # 95 for mult = 3


def to_int(bits):
    v = 0
    for k, b in enumerate(bits):
        v |= (b & 1) << k
    return v


def main(outdir: str, seed: int = 20261204) -> None:
    rng = random.Random(seed)
    os.makedirs(outdir, exist_ok=True)
    rows = []
    for mu in range(256):
        ts = [0, RADIUS]
        for lo, hi in ((1, 31), (32, 63), (64, RADIUS)):
            ts += [rng.randint(lo, hi), rng.randint(lo, hi)]
        ts.append(rng.randint(RADIUS + 1, 2 * RADIUS + 1))
        for t in ts:
            bits = rm_encode_byte(mu, MULT)
            for p in rng.sample(range(NBITS), t):
                bits[p] ^= 1
            ref = rm_decode_block(bits, MULT)
            if t <= RADIUS:
                assert ref == mu, (mu, t, ref)
            mask = [rng.randrange(2) for _ in range(NBITS)]
            sh0 = [b ^ m for b, m in zip(bits, mask)]
            rows.append((mu, t, ref, to_int(bits), to_int(sh0), to_int(mask)))
    with open(os.path.join(outdir, "nv_cw.mem"), "w") as f:
        f.writelines(f"{r[3]:096x}\n" for r in rows)
    with open(os.path.join(outdir, "nv_cw0.mem"), "w") as f:
        f.writelines(f"{r[4]:096x}\n" for r in rows)
    with open(os.path.join(outdir, "nv_cw1.mem"), "w") as f:
        f.writelines(f"{r[5]:096x}\n" for r in rows)
    with open(os.path.join(outdir, "nv_exp.mem"), "w") as f:
        f.writelines(f"{r[2]:02x}\n" for r in rows)
    with open(os.path.join(outdir, "nv_meta.csv"), "w") as f:
        f.write("idx,mu,t,ref,in_radius\n")
        for i, r in enumerate(rows):
            f.write(f"{i},{r[0]},{r[1]},{r[2]},{int(r[1] <= RADIUS)}\n")
    n_in = sum(1 for r in rows if r[1] <= RADIUS)
    n_diff = sum(1 for r in rows if r[1] > RADIUS and r[2] != r[0])
    print(f"wrote {len(rows)} vectors ({n_in} within radius {RADIUS}, "
          f"{len(rows) - n_in} beyond; {n_diff} beyond-radius decode to a "
          f"different byte) -> {outdir}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "../sim/vectors")
