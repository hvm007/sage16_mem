# sage16_mem

A 16-PE (4×4) broadcast, output-stationary MAC fabric with **per-PE local SRAM**,
an **end-to-end mod-3 residue check**, **checksum-based fault localization and
repair**, and a March-style **BIST** over all 16 memories. The array is
parameterized (4×4 / 8×8 / 16×16) and every reliability feature is behind a
build-time switch, so the plain fabric and each protected configuration are the
same RTL with features gated in or out.

Matched **systolic**, **DMR**, and **TMR** baselines are included so overhead can
be measured against alternatives on one flow.

## Layout

```
rtl/
  pe.v                  Processing element: 16×16 MAC + operand mux + residue self-check
  sage16_4x4_mac.v      NxN broadcast fabric: PEs + rails + paired 256×32 SRAMs
  mod3_reduce.v         Carry-free mod-3 residue (2-bit chunks; 4 == 1 mod 3)
  mod7_reduce.v         mod-7 sibling (optional lane, off by default)
  pe_residue_checker.v  Residue predict-vs-actual comparator
  checker_guard.v       Online self-test for the checkers themselves
  abft_checksum.v       Per-row plain + 2^j-weighted checksum PEs (rail free-riders)
  abft_locate.v         Per-row erasure decode + exact correction
  selfval_reduce.v      Checksum == mean-reduction (self-validating pooling)
  sram_1rw_256x32.v     256×32 1RW SRAM — sim / FPGA-BRAM / ASIC-macro backends
  sram_bist_ctrl.v      March-style BIST over all 16 SRAMs
  systolic_4x4_mac.v    Matched systolic baseline
  dmr_top.v / tmr_top.v Modular-redundancy baselines
  syn_*_top.v           Synthesis wrappers (fabric / ABFT path / systolic)
  matmul|conv3x3|quat_sage16.v, sage16_top.v, sage16_mem_top.v   kernels + tops
sim/                    Icarus-Verilog testbenches (see below)
flow/asic/              Genus TCL + run scripts (Nangate 45nm, TT)
flow/fpga/              Vivado TCL + Artix-7 constraints
```

## Build-time configuration

Reliability is gated so that each configuration is the *same* RTL:

| Parameter | Where | Meaning |
|---|---|---|
| `GEN_CHECK` | fabric, PE | Legacy umbrella: 0 disables all checking |
| `RAIL_CHECK_EN` | fabric | Rail transport checks (defaults to `GEN_CHECK`) |
| `PE_CHECK_EN` | fabric, PE | Per-PE residue self-check (defaults to `GEN_CHECK`) |
| `RESIDUE_MOD7` | PE | Adds a mod-7 lane. **Off by default** — mod-3 plus the checksum backstop already gives exact correction |
| `ROWS`, `COLS` | fabric, ABFT | Array dimensions (4/8/16 exercised) |

Setting `RAIL_CHECK_EN` and `PE_CHECK_EN` independently isolates rail-check cost
from PE-check cost.

## Simulation (Icarus Verilog)

```bash
# BIST over all 16 SRAMs
iverilog -o build/tb_sram_bist sim/tb_sram_bist.v rtl/sram_1rw_256x32.v \
         rtl/pe.v rtl/sage16_4x4_mac.v rtl/sram_bist_ctrl.v rtl/sage16_mem_top.v
vvp build/tb_sram_bist
```

Testbenches of note — fault injection is **testbench-side** (`force`/`release`);
the datapath contains no injection hooks:

| Bench | Checks |
|---|---|
| `tb_fault_containment` / `tb_systolic_containment` | Corrupted outputs per fault, broadcast vs systolic |
| `tb_self_repair` | Recompute one faulty output on a spare PE |
| `tb_erasure_abft` | Checksum repair: 1 and 2 faults per row |
| `tb_abft_fallback` | Checksum locate+correct when the residue misses |
| `tb_syndrome` | Resolving a faulty PE from a faulty rail |
| `tb_fault_campaign` | Randomized campaign, 3 permanent-fault models |
| `tb_residue_coverage` | Residue detection coverage |
| `tb_checker_selftest` | The checkers check themselves |
| `tb_scaling` | Mechanism at 4×4 / 8×8 / 16×16 |
| `tb_checksum_reduction` | Checksum == mean reduction |
| `tb_mod7_unit` / `tb_mod3` | Residue reducers vs `%` reference |

## ASIC flow (Cadence Genus, Nangate 45nm, TT)

SRAMs are black-boxed so the comparison isolates logic. Edit the library path in
`flow/asic/synth_genus.tcl` first.

```bash
# scaling + ablation sweep over the fabric
SIZE=4 GEN_CHECK=1 genus -batch -files flow/asic/synth_genus.tcl
RAIL_CHECK_EN=1 PE_CHECK_EN=0 genus -batch -files flow/asic/synth_genus.tcl   # rails only
RAIL_CHECK_EN=0 PE_CHECK_EN=1 genus -batch -files flow/asic/synth_genus.tcl   # PE residue only
```

**The ABFT repair path is synthesized separately, and not at the compute clock.**
Repair is a rare, multi-cycle *event* path: constraining its deep combinational
chain to the fabric period makes the tool buy speed with area that the design
never uses. `run_genus_abft_periodsweep_tt.sh` sweeps the target period and
reports area at the knee of the area-vs-period curve:

```bash
SIZES="4" ./flow/asic/run_genus_abft_periodsweep_tt.sh $PWD          # find the knee
SIZES="4 8 16" PERIODS="<knee>" ./flow/asic/run_genus_abft_periodsweep_tt.sh $PWD
```

Hierarchy is preserved (`auto_ungroup none`) so runs stay comparable and
decomposable into checksum vs decoder area.

## FPGA flow (Vivado, Artix-7)

```bash
vivado -mode batch -source flow/fpga/synth_fpga.tcl -tclargs sage16_4x4_mac 6.0 ooc 1
```

## Status

RTL is feature-complete and simulation-verified. FPGA post-route and 45nm
synthesis flows have both been run; scripts here reproduce them. Some analysis
modules are developed separately and are not part of this tree.
