"""HQC inner Reed-Muller code [128, 8, 64], duplicated 3x/5x.

Reference for the block we will mask in hardware. Decoding follows the HQC
2025-08-22 spec (Sec. 3.4.3): the duplicated RM codeword is decoded with the
"Green machine":

  1. F (ExpandAndSum): map each of the 128 positions of the `mult` copies to
     sum_c (-1)^bit  ->  a signed integer in [-mult, +mult].   (LINEAR)
  2. FHT: 128-point Fast (Walsh-)Hadamard Transform.            (LINEAR)
  3. FindPeaks: index of maximum absolute value gives the 7 coordinate bits;
     the sign gives the all-ones (8th) bit. Tie-break: smaller index.  (NONLINEAR)

Message byte mu in [0,256): bits 0..6 select the coordinate function, bit 7 is
the all-ones coefficient.  codeword[j] = mu7 XOR <mu[0:7], bits(j)>.
"""

from __future__ import annotations

RM_N = 128          # inner Reed-Muller length
RM_LOG = 7          # log2(RM_N)
MULTIPLICITY = {1: 3, 3: 5, 5: 5}   # HQC-1 -> 3, HQC-3/5 -> 5


def _popcount_parity(x: int) -> int:
    return bin(x).count("1") & 1


def rm_encode_byte(mu: int, mult: int) -> list[int]:
    """Encode one message byte to a duplicated RM codeword (128*mult bits)."""
    assert 0 <= mu < 256
    lin = mu & 0x7F          # 7 coordinate bits
    const = (mu >> 7) & 1    # all-ones coefficient
    base = [const ^ _popcount_parity(lin & j) for j in range(RM_N)]
    return base * mult       # duplicate `mult` times


def expand_and_sum(bits: list[int], mult: int) -> list[int]:
    """Step 1 (F): sum (-1)^bit over the `mult` copies -> 128 signed ints."""
    out = [0] * RM_N
    for c in range(mult):
        off = c * RM_N
        for j in range(RM_N):
            out[j] += 1 - 2 * bits[off + j]   # bit 0 -> +1, bit 1 -> -1
    return out


def fht(vec: list[int]) -> list[int]:
    """Step 2: in-place 128-point Fast Walsh-Hadamard Transform (natural order).

    W[s] = sum_j vec[j] * (-1)^<s,j>.
    """
    a = list(vec)
    h = 1
    while h < RM_N:
        for i in range(0, RM_N, h * 2):
            for j in range(i, i + h):
                x, y = a[j], a[j + h]
                a[j] = x + y
                a[j + h] = x - y
        h *= 2
    return a


def find_peaks(w: list[int]) -> int:
    """Step 3 (nonlinear): argmax |w|, sign -> 8th bit. Tie-break: smaller index.

    For a clean codeword, w[lin] = +/- 128*mult, others 0. Sign encodes the
    all-ones bit: w>0 means const bit = 0.
    """
    best_loc = 0
    best_abs = -1
    best_val = 0
    for s in range(RM_N):
        a = w[s] if w[s] >= 0 else -w[s]
        if a > best_abs:          # strict -> keeps the smallest index on ties
            best_abs = a
            best_loc = s
            best_val = w[s]
    const = 0 if best_val > 0 else 1
    return (const << 7) | best_loc


def rm_decode_block(bits: list[int], mult: int) -> int:
    """Decode one duplicated RM codeword (128*mult bits) to a message byte."""
    return find_peaks(fht(expand_and_sum(bits, mult)))
