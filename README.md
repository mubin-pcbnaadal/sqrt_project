# Generic Integer Square Root Architectures on FPGA (VHDL)

ADE mini-project – M2 Integrated Circuits and Systems, Université Paris-Saclay

Design, verification and comparison of several hardware architectures that compute the
**integer square root** of an unsigned number:

```
Result = floor( sqrt(A) )      A : 2n bits,  Result : n bits,  n = 32 (generic)
```

The circuit is meant to be used as a **coprocessor**. Sequential versions use a
`start` / `finished` handshake:

1. The CPU puts `A` on the input and sets `start = 1`.
2. The circuit computes.
3. It sets `finished = 1` when `Result` is valid.
4. The CPU reads `Result` and sets `start = 0`. The circuit returns to idle.

---

## Algorithms

### 1. Newton's method
`x(k+1) = ( x(k) + A / x(k) ) / 2`, with integer division.

- **Initial guess:** `x0 = 2^k − 1`, where `k = ceil(bitlength(A) / 2)`. This is always ≥ √A, fits in n bits, and is within a factor of 2 of the root.
- **Stop rule:** stop when `x(k+1) >= x(k)`. The result is `x(k)`.
  > The handout's rule ("two equal consecutive results") never stops for some inputs.
  > For example, A = 15 oscillates 3 ↔ 4 forever. The rule used here always terminates.
- `A = 0` is handled separately (no division by zero).
- Worst case for n = 32: **7 iterations**. This is bounded analytically and confirmed by an exhaustive check up to n = 10 and ~2 million random inputs at n = 32.

### 2. Modified non-restoring algorithm (Li & Chu, ICCD'96)
Computes one result bit per iteration, MSB first (n iterations). In hardware, every
operation becomes wiring plus a single adder/subtracter:

| Algorithm             | Hardware                                         |
|-----------------------|--------------------------------------------------|
| `D / 2^(2n-2)`        | the 2 MSBs of D                                  |
| `D * 4`               | shift D left by 2                                |
| `R*4 + D/2^(2n-2)`    | shift R left by 2, append the 2 MSBs of D        |
| `4Z+1` / `4Z+3`       | `Z & "01"` / `Z & "11"`                          |
| `Z = 2Z + bit`        | shift Z left by 1, new bit = `not sign(R)`       |

The remainder R needs **n + 2 bits** (signed). The simulation confirms the worst case
R = 2^33 − 2 for A = 2^64 − 1.

---

## Repository structure

```
sqrt_project/
├── src/
│   ├── sqrt_newton.vhd      Arch 1 – sequential, Newton
│   ├── sqrt_seq.vhd         Arch 2 – sequential, non-restoring
│   ├── sqrt_comb.vhd        Arch 3 – combinational, non-restoring
│   └── sqrt_comb_reg.vhd    Arch 3 – timing wrapper (registers around sqrt_comb, Quartus only)
├── tb/
│   ├── tb_sqrt_newton.vhd
│   ├── tb_sqrt_seq.vhd
│   └── tb_sqrt_comb.vhd
├── quartus/                 Quartus Prime Lite project (sqrt.qpf)
└── README.md
```

---

## Tools and target

| Item       | Value                                                        |
|------------|--------------------------------------------------------------|
| Synthesis  | Intel Quartus Prime Lite 25.1                                |
| Simulation | ModelSim – Intel FPGA Starter Edition 2020.1 (also checked with GHDL 4.1) |
| FPGA       | Intel MAX 10 – **10M50DAF484C6GES** (DE10-Lite board)        |
| Timing     | Slow 1200 mV 85 °C model (worst case)                        |

No board programming is required. All results come from simulation and from synthesis
and timing analysis.

---

## Verification

Every testbench:
- runs **in a single simulation** the required values
  `A = 0, 1, 7, 15, 512, 5499030, 1194877489`, plus the extra worst case `A = 2^64 − 1`
- uses the `start` / `finished` handshake (sequential architectures)
- checks every result automatically with `assert` and prints it in full 64-bit decimal

| A                     | Expected Result |
|-----------------------|-----------------|
| 0                     | 0               |
| 1                     | 1               |
| 7                     | 2               |
| 15                    | 3               |
| 512                   | 22              |
| 5,499,030             | 2,345           |
| 1,194,877,489         | 34,567          |
| 2^64 − 1              | 4,294,967,295   |

In addition, each design was simulated **exhaustively** (every possible input) for
n = 1 … 8 (n = 1 … 9 for Arch 3) with **0 errors**.

---

## Results so far (n = 32, MAX 10, Slow 1200 mV 85 °C)

| Architecture                    | Logic elements | Registers | 9-bit mult. | Fmax        | Worst-case cycles | Worst-case time |
|---------------------------------|---------------:|----------:|------------:|------------:|------------------:|----------------:|
| 1 – Sequential Newton           | 5,071          | 100       | 0           | 3.3 MHz     | 8 (1 load + 7)    | ≈ 2.42 µs       |
| 2 – Sequential non-restoring    | 215            | 138       | 0           | 240.91 MHz  | 33 (1 load + 32)  | ≈ 137 ns        |
| 3 – Combinational               | *pending*      | *pending* | –           | *pending*   | 0 (pure logic)    | *pending*       |
| 4 – Pipelined                   | –              | –         | –           | –           | –                 | –               |
| 5 – Structural (1 add/sub)      | –              | –         | –           | –           | –                 | –               |

### Observations
- **Newton** needs about 4× fewer cycles, but each cycle contains a full 64 ÷ 32-bit
  combinational divider. The result is a 73× slower clock and a 24× larger circuit, so
  Newton is ~18× slower overall.
- **Non-restoring** uses only shifts and one adder/subtracter per iteration. It is small
  and fast. Its 138 registers match the design exactly:
  D (64) + R (34) + Z (32) + counter (5) + state (2) + finished (1).
- Newton's cycle count depends on A (1 to 8 cycles). Non-restoring always takes 33.

---

## How to run

### Simulation (ModelSim Transcript)
```tcl
cd C:/Users/Mubin/Documents/sqrt_project
vlib work
vcom src/sqrt_seq.vhd tb/tb_sqrt_seq.vhd      # or sqrt_newton / sqrt_comb
vsim work.tb_sqrt_seq
add wave -radix unsigned sim:/tb_sqrt_seq/*
run -all
```
Export a waveform (white background, PostScript):
```tcl
write wave -start 0ns -end 3005ns C:/Users/Mubin/Documents/sqrt_report/arch2_seq_overview.ps
```

### Synthesis (Quartus)
1. Open `quartus/sqrt.qpf`.
2. Right-click the architecture file → **Set as Top-Level Entity**.
   For Arch 3, use `sqrt_comb_reg`.
3. **Start Compilation**, then read **Flow Summary** and
   **Timing Analyzer → Slow 1200mV 85C Model → Fmax Summary**.

---

## Progress

### Done
- [x] Project setup: Quartus project on MAX 10, ModelSim flow
- [x] **Arch 1 – Sequential Newton:** code, testbench, simulation, synthesis, waveforms
- [x] **Arch 2 – Sequential non-restoring:** code, testbench, simulation, synthesis, waveforms
- [x] **Arch 3 – Combinational:** code, timing wrapper and testbench written and verified (GHDL)

### Left to do
- [ ] **Arch 3:** run in ModelSim, compile in Quartus (Fmax, resources), export waveform
- [ ] **Arch 4 – Pipelined:** n stages with registers between them (one result per clock
      after n cycles of latency), plus the **special testbench where A changes every clock cycle**
- [ ] **Arch 5 – Structural:** datapath of elementary blocks (registers, shift registers,
      multiplexers, **one adder/subtracter**) + FSM control unit, assembled with `port map`.
      Main objective: minimum circuit size
- [ ] Simulate and synthesize Arch 4 and 5, export waveforms
- [ ] Datapath and FSM diagrams (Arch 5), block diagrams for each architecture
- [ ] **Final report (PDF):** algorithms, one section per architecture (principle, diagram,
      key code, waveforms, synthesis results), performance comparison table, conclusion
- [ ] Appendix: full VHDL source code

---

## Reference
Yamin Li and Wanming Chu, *"A New Non-Restoring Square Root Algorithm and Its VLSI
Implementations"*, ICCD'96, International Conference on Computer Design.
