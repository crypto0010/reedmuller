# reedmuller — First-order masked Reed–Muller decoder for HQC-128 on FPGA

Verilog sources of the HQC-128 Reed–Muller decoder RM(1,7) with multiplicity 3
([384, 8] code), in four unmasked architectures and two first-order masked
(Domain-Oriented Masking, DOM) designs, together with the testbenches, test
vectors, implementation scripts and the on-board self-test used for the
evaluation.

## Contents

| Directory | Contents |
|---|---|
| `rtl/` | Decoder and gadget RTL (Verilog-2001) |
| `sim/` | Noisy-codeword testbench `tb_noisy.v`, latency testbench `tb_cycles_v2.v`, runner `run_noisy.ps1` |
| `sim/vectors/` | 2,304 test vectors (2,048 within the decoding radius, 256 beyond; seed 20261204) |
| `scripts/` | Python vector generator and reference RM encoder/decoder |
| `impl/` | Uniform out-of-context implementation wrapper and Vivado script |
| `silicon/` | 100 MHz on-board self-test (top level, XDC for Digilent Nexys A7-100T, floorplan, build and JTAG read-out scripts) |

### Decoder variants (`rtl/`)

| Define (`tb_noisy.v`, `ooc_wrap.v`) | Top module | Description |
|---|---|---|
| `V_COMB` | `rm_decoder` | Unrolled, combinational |
| `V_FOLDED_RF` | `rm_decoder_folded` | Folded FHT, register file |
| `V_FOLDED_LUTRAM` | `rm_decoder_bram` | Folded FHT, synchronous (LUTRAM) memory |
| `V_STREAM` | `rm_decoder_stream` | Streaming single-delay-feedback FHT (`fht_stream`) |
| `V_MASKED_V1` | `masked_rm_decoder` | Masked, revision 1 (kept as a reference; known first-order flaws) |
| `V_MASKED_V2` | `masked_rm_decoder_v2` | Masked, revision 2 (recommended) |

Masked revision 2 (`masked_rm_decoder_v2`) consists of:

* `masked_expand_v2`: share-wise ExpandAndSum with a glitch-robust one-bit
  Boolean-to-arithmetic conversion (`b2a_bit_dom`).
* Two `fht_stream` instances, one per share.
* `masked_findpeaks_v2`: masked argmax built from DOM gadgets (`sec_and_dom`,
  `sec_add_dom`, `sec_mux_dom`, `a2b_dom`, `cmp_geq_dom`, `sec_abs_dom_v2`).

Fresh randomness is supplied on the `rnd_in` port. Latency is data-independent
(13,163 cycles).

## Results (Artix-7 xc7a100tcsg324-1, Vivado 2025.2)

| Variant | LUT | FF | Fmax (MHz) | Cycles |
|---|---|---|---|---|
| Unrolled | 54,393 | 0 | 3.8 | 1 |
| Folded RF | 10,359 | 1,605 | 90.4 | 706 |
| Folded LUTRAM | 3,301 | 1,620 | 106.7 | 1,282 |
| Streaming SDF | 295 (+72 SRL) | 81 | 129.4 | 1,284 |
| Masked rev. 1 | 8,134 | 8,484 | 99.6 | 14,066 |
| Masked rev. 2 | 996 (+144 SRL) | 833 | 142.6 | 13,163 |

All six variants pass all 2,304 noisy vectors. On a Digilent Nexys A7-100T
board at 100 MHz, the masked revision-2 decoder ran 1,891,436 random noisy
decodes against the unmasked reference with no mismatch.

## Usage

**Simulation** (Vivado xsim, Windows PowerShell):

```powershell
cd sim
$env:VIVADO_BIN = "C:\AMDDesignTools\2025.2\Vivado\bin"   # optional
powershell -File run_noisy.ps1 V_MASKED_V2               # expects RESULT: PASS (2304/2304)
```

**Regenerate the test vectors:**

```
cd scripts && python gen_noisy_vectors.py ../sim/vectors
```

**Out-of-context implementation** (one variant, clock period in ns):

```
vivado -mode batch -source impl/ooc_timing.tcl -tclargs V_MASKED_V2 10.0 v_masked_v2_p10
```

**On-board self-test** (Nexys A7-100T):

```
vivado -mode batch -source silicon/build_selftest_fp.tcl
vivado -mode batch -source silicon/program_readout.tcl -tclargs 60 proj_fp
```

The JTAG debug core (VIO) exposes the self-test counters:

* `n_total`, `n_in`: decodes, and decodes within the decoding radius;
* `n_mis_truth`, `n_mis_ref`: mismatches against the transmitted message and
  against the unmasked reference.

The board LEDs show:

* LD0: pass;
* LD1: any mismatch;
* LD2: heartbeat;
* LD3: decode-counter bit 12.

## Security scope

The masking claims are first-order and hold within the glitch- and
transition-extended robust probing model, as evaluated in simulation (PROLEAD).
No physical (power/EM) leakage assessment has been performed.

## License

MIT License, see [LICENSE](LICENSE).
