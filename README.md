# Generic Square Root Architectures on FPGA (VHDL)

Five hardware architectures that compute the integer square root

$$\text{Result} = \lfloor \sqrt{A} \rfloor$$

of a 64-bit unsigned operand, written in generic VHDL, verified by simulation and synthesised on an **Intel/Altera Cyclone II FPGA (EP2C20F484C7, Terasic DE1 board)** with a **50 MHz** clock constraint.

> Mini-project of the course **Advanced Digital Electronics (ADE)**, M2 Integrated Circuits and Systems (ICS), Université Paris-Saclay (CentraleSupélec / Télécom Paris).
> Author: **Mubinur Rashid Tahjib**. Supervisor: Hervé Mathias.

The full report (algorithms, diagrams, simulation, synthesis, all code) is in [`docs/report/`](docs/report), in three lengths: [full](docs/report/ADE_report_full.pdf), [medium](docs/report/ADE_report_medium.pdf) and [short](docs/report/ADE_report_short.pdf).

---

## Contents

- [Results at a glance](#results-at-a-glance)
- [Interface](#interface)
- [Repository structure](#repository-structure)
- [Architecture 1: Sequential Newton](#architecture-1-sequential-newton)
- [Architecture 2: Sequential non-restoring](#architecture-2-sequential-non-restoring)
- [Architecture 3: Combinational](#architecture-3-combinational)
- [Architecture 4: Pipelined](#architecture-4-pipelined)
- [Architecture 5: Structural](#architecture-5-structural)
- [Comparison](#comparison)
- [How to simulate](#how-to-simulate)
- [How to synthesise](#how-to-synthesise)

---

## Results at a glance

Cyclone II EP2C20F484C7, Quartus II 13.0.1 SP1 Web Edition, Slow Model, 50 MHz constraint.

| | Arch. 1 | Arch. 2 | Arch. 3 | Arch. 4 | Arch. 5 |
|---|---|---|---|---|---|
| Type | Newton, sequential | non-restoring, sequential | non-restoring, combinational | non-restoring, pipelined | non-restoring, structural |
| Logic elements | 5 079 | 214 | 2 670 | 2 203 | **210** |
| Registers | 100 | 138 | 0 | 2 110 | 137 |
| F<sub>max</sub> | 2.38 MHz | **150.83 MHz** | – <sup>(a)</sup> | 123.96 MHz | 143.74 MHz |
| Clock cycles per result | up to 8 | 33 | – | 32 (latency) | 33 |
| Time for one result | 3.36 µs | 219 ns | **161 ns** | 258 ns | 230 ns |
| Results per second | 0.3 M | 4.6 M | 6.2 M | **124 M** | 4.3 M |
| Meets 50 MHz | ❌ | ✅ | ❌ <sup>(b)</sup> | ✅ | ✅ |

<sup>(a)</sup> No clock: 161 ns propagation delay (6.21 MHz with input/output registers).
<sup>(b)</sup> Not in a single 20 ns cycle (needs 9 cycles at 50 MHz).

<p align="center"><img src="docs/images/diagrams/comparison_bars.png" width="780"></p>

All architectures were checked with the same test values:

| A | ⌊√A⌋ |
|---:|---:|
| 0 | 0 |
| 1 | 1 |
| 7 | 2 |
| 15 | 3 |
| 512 | 22 |
| 5 499 030 | 2 345 |
| 1 194 877 489 | 34 567 |
| 2⁶⁴ − 1 = 18 446 744 073 709 551 615 | 4 294 967 295 |
| 1 160 772 457 200 947 787 (Newton worst case) | 1 077 391 505 |

---

## Interface

All designs are **generic** in `n` (A on `2n` bits, Result on `n` bits; `n = 32` here) and share the same coprocessor interface:

| Port | Dir | Width | Role |
|---|---|---|---|
| `clk` | in | 1 | clock |
| `reset` | in | 1 | asynchronous reset, active high |
| `start` | in | 1 | request: A is valid, start the computation |
| `A` | in | 2n = 64 | operand (unsigned) |
| `Result` | out | n = 32 | ⌊√A⌋ |
| `finished` | out | 1 | answer: Result is valid |

<p align="center">
  <img src="docs/images/diagrams/system.png" width="430">
  <img src="docs/images/diagrams/handshake.png" width="480">
</p>

Handshake: the processor puts `A` and sets `start = 1`; the coprocessor sets `finished = 1` when `Result` is valid; the processor reads it and releases `start`; the coprocessor clears `finished`.
(Architecture 3 has no clock; Architecture 4 uses `start`/`finished` as input/output *valid* flags, one operand per clock.)

---

## Repository structure

```
.
├── src/                        synthesisable VHDL
│   ├── sqrt_newton.vhd         Arch. 1  sequential Newton
│   ├── sqrt_seq.vhd            Arch. 2  sequential non-restoring
│   ├── sqrt_comb.vhd           Arch. 3  combinational
│   ├── sqrt_comb_reg.vhd       Arch. 3  timing wrapper (input/output registers, only to measure Fmax)
│   ├── sqrt_pipe.vhd           Arch. 4  pipelined
│   ├── sqrt_struct.vhd         Arch. 5  structural, top level
│   ├── struct_blocks.vhd       Arch. 5  elementary blocks (registers + the single adder)
│   └── struct_control.vhd      Arch. 5  control unit (FSM)
├── tb/                         one self-checking testbench per architecture
├── legacy/arch5_first_version/ first (slower) version of Arch. 5, kept for reference
├── quartus/
│   ├── sqrt_50MHz.sdc          50 MHz clock constraint
│   └── run_all.tcl             optional script: synthesise all 5 designs
└── docs/
    ├── report/                 report PDF (full / medium / short)
    └── images/                 diagrams, waveforms, synthesis screenshots
```

| Architecture | Top-level entity | Files to compile (in order) | Testbench |
|---|---|---|---|
| 1 | `sqrt_newton` | `sqrt_newton.vhd` | `tb_sqrt_newton.vhd` |
| 2 | `sqrt_seq` | `sqrt_seq.vhd` | `tb_sqrt_seq.vhd` |
| 3 | `sqrt_comb` (`sqrt_comb_reg` for timing) | `sqrt_comb.vhd` (+ `sqrt_comb_reg.vhd`) | `tb_sqrt_comb.vhd` |
| 4 | `sqrt_pipe` | `sqrt_pipe.vhd` | `tb_sqrt_pipe.vhd` |
| 5 | `sqrt_struct` | `struct_blocks.vhd`, `struct_control.vhd`, `sqrt_struct.vhd` | `tb_sqrt_struct.vhd` |

---

## Architecture 1: Sequential Newton

**Idea.** Newton's method applied to f(x) = x² − A gives, in integers,

$$x_{k+1} = \left\lfloor \frac{x_k + \lfloor A / x_k \rfloor}{2} \right\rfloor$$

Starting **above** the root, the sequence decreases strictly and never goes below ⌊√A⌋, so the computation stops as soon as the new estimate is not smaller than the current one (x<sub>k+1</sub> ≥ x<sub>k</sub> ⇒ Result = x<sub>k</sub>).
The initial value is x₀ = 2<sup>k</sup> − 1 with k = ⌈b/2⌉ (b = number of significant bits of A): always above the root, close to it, and cheap to compute (a leading-one detector and a thermometer decoder). A = 0 is handled separately.

At most **7 iterations** for n = 32 (8 clock cycles including the load), but **each iteration contains a full 64-bit division**.

<p align="center"><img src="docs/images/diagrams/arch1_convergence.png" width="430"></p>

| FSM | Datapath, one iteration per clock (values for A = 512) |
|---|---|
| <img src="docs/images/diagrams/arch1_fsm.png" width="400"> | <img src="docs/images/diagrams/arch1_datapath_compute.png" width="520"> |

<p align="center"><img src="docs/images/diagrams/arch1_datapath_idle.png" width="620"><br><em>Initial value x₀ in state IDLE (A = 512 → k = 5, x₀ = 31)</em></p>

**Simulation.** A = 512: 31 → 23 → 22 → 22 (stop), Result = 22 in 4 cycles.

<p align="center"><img src="docs/images/waveforms/arch1_wave_zoom_512.png" width="900"></p>

**Synthesis.** 5 079 LEs, 100 registers, **F<sub>max</sub> = 2.38 MHz**, setup slack at 50 MHz = **−401 ns** → does **not** meet 50 MHz. The 64-bit divider (a chain of 64 subtract-and-select rows) dominates both area (≈ 90 %) and delay.

<details><summary>Quartus reports</summary>

<img src="docs/images/synthesis/arch1_c2_summary.png" width="480">
<img src="docs/images/synthesis/arch1_c2_fmax.png" height="60"> <img src="docs/images/synthesis/arch1_c2_setup.png" height="60">
</details>

---

## Architecture 2: Sequential non-restoring

**Idea.** Digit-by-digit square root, like a long division: A is read two bits at a time from the left and each clock cycle produces **one bit** of the root. The **non-restoring** form keeps a signed remainder and never undoes a subtraction:

```
R_shift = 4R + (next 2 bits of A)
R_new   = R_shift - (4Z + 1)   if R >= 0
          R_shift + (4Z + 3)   if R <  0
Z_new   = 2Z + (1 if R_new >= 0 else 0)
after n steps: Z = floor(sqrt(A))
```

One adder/subtracter of **n + 2 = 34 bits**, n = 32 iterations, **33 clock cycles** for every A. R needs n+2 bits: |R| ≤ 2Z+1 < 2<sup>n+1</sup>, plus a sign bit.

| FSM | Datapath (iteration 30 for A = 512) |
|---|---|
| <img src="docs/images/diagrams/arch2_fsm.png" width="400"> | <img src="docs/images/diagrams/arch2_datapath.png" width="520"> |

Iterations for A = 512: R = −1 (Z = 0) for iterations 1–27, then Z = 1, 2, 5, 11, **22**.

<p align="center"><img src="docs/images/waveforms/arch2_seq_overview.png" width="900"></p>
<p align="center"><img src="docs/images/waveforms/arch2_wave_end_512.png" width="900"><br><em>End of the computation of A = 512 (markers 1–7: last iterations, DONE, handshake)</em></p>

**Synthesis.** **214 LEs**, 138 registers, **F<sub>max</sub> = 150.83 MHz**, slack +13.370 ns → meets 50 MHz. One result in 33 × 6.63 ns ≈ **219 ns** (660 ns at 50 MHz). Critical path: one 34-bit carry chain between registers.

<details><summary>Quartus reports</summary>

<img src="docs/images/synthesis/arch2_c2_summary.png" width="480">
<img src="docs/images/synthesis/arch2_c2_fmax.png" height="60"> <img src="docs/images/synthesis/arch2_c2_setup.png" height="60">
</details>

---

## Architecture 3: Combinational

**Idea.** The 32 iterations of Architecture 2 are **unrolled in space**: 32 add/subtract stages in series, no register, no clock, no FSM. In VHDL, a `for` loop over **variables** inside a combinational process is copied 32 times by synthesis.

<p align="center"><img src="docs/images/diagrams/arch3_chain.png" width="720"></p>
<p align="center"><img src="docs/images/diagrams/arch3_stage.png" width="620"><br><em>One stage = one iteration of Architecture 2</em></p>

<p align="center"><img src="docs/images/waveforms/arch3_comb_overview.png" width="900"></p>

**Synthesis.** `sqrt_comb` alone: **2 670 LEs, 0 registers**. With the timing wrapper `sqrt_comb_reg` (input/output registers): F<sub>max</sub> = 6.21 MHz, worst path `A_reg[63] → Result[0]` = **161 ns** (≈ 5 ns per stage). Fastest single result of the project, but the chain cannot fit in one 20 ns cycle.

<details><summary>Quartus reports</summary>

<img src="docs/images/synthesis/arch3_c2_summary.png" width="420"> <img src="docs/images/synthesis/arch3_c2_summary_reg.png" width="420">
<img src="docs/images/synthesis/arch3_c2_fmax.png" height="60"> <img src="docs/images/synthesis/arch3_c2_setup.png" height="60">
<img src="docs/images/synthesis/arch3_c2_path.png" width="700">
</details>

---

## Architecture 4: Pipelined

**Idea.** A **register bank after every stage** of Architecture 3. The latency is 32 cycles, but a **new operand enters and a new result leaves at every clock cycle**. A chain of valid bits V₁…V₃₂ travels with the data (`start` = input valid, `finished` = output valid).

<p align="center"><img src="docs/images/diagrams/arch4_pipeline.png" width="620"></p>

Optimisations of the stages:
1. **One adder per stage**: a − b = a + not(b) + 1, the operand inverted with XOR gates and the "+1" added as an extra LSB (no adder + subtracter + mux).
2. **Stages only as wide as needed**: stage s is s+3 bits wide (3 … 34 bits) → 2 144 useful register bits instead of 4 192.
3. **Reset on all pipeline registers** (+ `AUTO_SHIFT_REGISTER_RECOGNITION OFF`) so that Quartus keeps fast flip-flops instead of RAM-based shift registers.

<p align="center"><img src="docs/images/diagrams/arch4_stage_width.png" width="430"></p>

<p align="center"><img src="docs/images/waveforms/arch4_pipe_overview.png" width="900"></p>
<p align="center"><img src="docs/images/waveforms/arch4_pipe_outputs.png" width="900"><br><em>18 operands on 18 consecutive cycles → 18 results on 18 consecutive cycles, 32 cycles later</em></p>

**Synthesis.** 2 203 LEs (1 180 combinational), 2 110 registers, 0 memory bits, **F<sub>max</sub> = 123.96 MHz**, slack +11.933 ns. Latency 32 × 8.07 ns ≈ 258 ns, throughput **124 M results/s** (50 M/s at 50 MHz).

<details><summary>Quartus reports</summary>

<img src="docs/images/synthesis/arch4_c2_summary.png" width="480">
<img src="docs/images/synthesis/arch4_c2_fmax.png" height="60"> <img src="docs/images/synthesis/arch4_c2_setup.png" height="60">
</details>

---

## Architecture 5: Structural

**Idea.** Architecture 2 rebuilt as an explicit circuit: a **datapath of elementary blocks** (`struct_blocks.vhd`) with **a single arithmetic block**, driven by a separate **FSM** (`struct_control.vhd`), connected in `sqrt_struct.vhd`.

| Block | Instance | Behaviour |
|---|---|---|
| `shreg_load2` | D (64) | load A, or shift left by 2 |
| `reg_clr_en` | R (34) | clear, or load R_new |
| `shreg_inv1` | Y (32) | clear, or shift left with '1' in and conditional inversion |
| `adder` | ALU (34) | s = a + b — **the only arithmetic block** |

**Key trick: a plain adder instead of an adder/subtracter.** The datapath stores **Y = Z xor s** (s = sign of R) instead of Z. Then the operand is always `not(Y) & "11"`:

| sign of R | Y | `not(Y) & "11"` |
|---|---|---|
| R ≥ 0 | Z | −(4Z + 1) |
| R < 0 | not Z | 4Z + 3 |

so both cases become **one addition**: `R_new = R_shift + (not(Y) & "11")`.
Y is updated by `Y_new = (Y(n-2..0) xor t) & '1'` with `t = sign(R) xor sign(R_new)`, and `Result = Y xor sign(R)`.

| FSM (outputs decoded from the state) | Datapath (iteration 30 for A = 512) |
|---|---|
| <img src="docs/images/diagrams/arch5_fsm.png" width="400"> | <img src="docs/images/diagrams/arch5_datapath.png" width="560"> |

<p align="center"><img src="docs/images/waveforms/arch5_struct_overview.png" width="900"></p>
<p align="center"><img src="docs/images/waveforms/arch5_wave_end_512.png" width="900"><br><em>End of A = 512: Y = FFFFFFE9₁₆ = not(22), s = 1 → Result = 22</em></p>

**Synthesis (final version).** **210 LEs** (smallest design), 137 registers, **F<sub>max</sub> = 143.74 MHz**, slack +13.043 ns. 33 cycles → ≈ **230 ns** per result (660 ns at 50 MHz).

### Timing optimisation

| Step | Version | LEs | F<sub>max</sub> | Worst path |
|---|---|---|---|---|
| 1 | first version: adder/subtracter (`sub` control), register Z | 211 | 112.56 MHz | D(62) → R(33), 8.91 ns |
| 2 | plain adder, register Y = Z xor s | – | 123.90 MHz | state.IDLE → D(63), 8.11 ns |
| 3 | + D register shifts at every clock (final) | **210** | **143.74 MHz** | state.IDLE → D(63), 7.00 ns |
| ref. | Architecture 2 | 214 | 150.83 MHz | Z(0) → R(33), 6.67 ns |

1. **Add/sub control removed.** A Cyclone II logic element in arithmetic mode takes two data inputs plus the carry; an operand that is inverted *or not* by a third signal (`sub`) needs an extra logic level around the carry chain. The Y = Z xor s encoding turns it into a plain adder (+10 %).
2. **Simpler control of D.** Each bit of D had three choices (load / shift / hold) → two LUT levels. D is only read during COMPUTE, so it now shifts at every clock (`shift => '1'`): a 2:1 choice, one level (+16 %).

Overall **+28 %** (112.56 → 143.74 MHz), one LE fewer. The first version is kept in [`legacy/arch5_first_version/`](legacy/arch5_first_version).

<details><summary>Quartus reports</summary>

<img src="docs/images/synthesis/arch5_c2_summary.png" width="480">
<img src="docs/images/synthesis/arch5_c2_fmax.png" height="60"> <img src="docs/images/synthesis/arch5_c2_setup.png" height="60">
</details>

---

## Comparison

- **Newton (Arch. 1)**: few iterations, but each contains a 64-bit division → largest (24× Arch. 2), slowest, the only one far from 50 MHz. Efficient in software ≠ efficient in hardware.
- **Sequential non-restoring (Arch. 2 / 5)**: one bit per cycle, one adder → **smallest** (~210 LEs, 1 % of the FPGA), ~150 MHz, constant 33 cycles. **Best compromise for a coprocessor** that handles one operand at a time.
- **Combinational (Arch. 3)**: **shortest single computation** (161 ns), but 12× larger and not in one 50 MHz cycle.
- **Pipelined (Arch. 4)**: **highest throughput**, one result per clock (124 M/s, ~27× Arch. 2), at the cost of 2 110 registers.

| Need | Choice |
|---|---|
| Smallest circuit, occasional computations | Arch. 2 or 5 |
| Stream of operands | Arch. 4 |
| Shortest single result, no clock | Arch. 3 |
| Newton's method in hardware | not recommended (division) |

---

## How to simulate

### ModelSim (Intel FPGA Starter Edition)

From the repository root, e.g. Architecture 2:

```tcl
vlib work
vcom -2008 src/sqrt_seq.vhd tb/tb_sqrt_seq.vhd
vsim work.tb_sqrt_seq
add wave -radix unsigned /tb_sqrt_seq/*
run -all
```

Architecture 5 (compile order matters):

```tcl
vcom -2008 src/struct_blocks.vhd src/struct_control.vhd src/sqrt_struct.vhd tb/tb_sqrt_struct.vhd
vsim work.tb_sqrt_struct
run -all
```

### GHDL

```bash
ghdl -a --std=08 src/sqrt_seq.vhd tb/tb_sqrt_seq.vhd
ghdl -e --std=08 tb_sqrt_seq
ghdl -r --std=08 tb_sqrt_seq --vcd=wave.vcd     # open wave.vcd with GTKWave
```

Every testbench is **self-checking** (`assert` on each result, clock-cycle count) and prints a summary:

```
A = 512  ->  Result = 22   (33 clock cycles)
...
=== Simulation finished ===
```

---

## How to synthesise

Quartus II 13.0.1 SP1 Web Edition (last version supporting Cyclone II), device **EP2C20F484C7** (DE1).

1. Create a project (or import the board's `.qsf` global assignments: *Assignments → Import Assignments*).
2. Add the files of one architecture from `src/` (see the table above) and `quartus/sqrt_50MHz.sdc`.
3. Set the top-level entity (right-click the file → *Set as Top-Level Entity*).
4. *Processing → Start Compilation* (Ctrl+L).
5. Read *Flow Summary*, then *TimeQuest Timing Analyzer → Slow Model → Fmax Summary / Setup Summary*. A positive setup slack means the design meets 50 MHz.

Without the `.sdc` file, TimeQuest assumes a 1 GHz clock and every slack is negative. The *unconstrained paths* warning only concerns the I/O pins (no I/O delays are constrained) and is not an error.

Optional, all five designs in one go:

```bash
quartus_sh -t quartus/run_all.tcl <board>.qsf
```

---

## License

Academic project — free to read and reuse for learning purposes, with attribution.
