# Integer Square Root on FPGA – 5 Hardware Architectures in VHDL

**ADE mini-project** – M2 Integrated Circuits and Systems, Université Paris-Saclay
Target FPGA: Intel **MAX 10** (10M50DAF484C6GES, DE10-Lite) · Tools: Quartus Prime Lite 25.1, ModelSim Intel FPGA 2020.1

> **In one sentence:** we build a hardware block that computes the square root of a
> 64-bit number in **five different ways**, prove each one gives the right answer,
> and compare which is **faster** and which is **smaller**.

> 📘 **How every file works, with the theory behind it:** see [`docs/CODE_GUIDE.md`](docs/CODE_GUIDE.md).

---

## Table of contents
1. [The problem](#1-the-problem)
2. [The two algorithms](#2-the-two-algorithms)
3. [The five architectures](#3-the-five-architectures)
4. [How we verify a design](#4-how-we-verify-a-design)
5. [Architecture 1 – Sequential Newton](#5-architecture-1--sequential-newton)
6. [Architecture 2 – Sequential non-restoring](#6-architecture-2--sequential-non-restoring)
7. [Architecture 3 – Combinational](#7-architecture-3--combinational)
8. [Architecture 4 – Pipelined](#8-architecture-4--pipelined)
9. [Architecture 5 – Structural](#9-architecture-5--structural-one-addersubtracter)
10. [Comparison so far](#10-comparison-so-far)
11. [Project status – done and left](#11-project-status--done-and-left)
12. [Repository structure and how to run](#12-repository-structure-and-how-to-run)

---

## 1. The problem

We want a circuit that computes the **integer square root**: the largest whole number
whose square is not bigger than A. Decimals are dropped.

```
Result = floor( sqrt(A) )        A : 64 bits (2n),   Result : 32 bits (n),   n = 32
```

| A | real √A | Result |
|---|---|---|
| 15 | 3.87 | **3** |
| 512 | 22.6 | **22** |
| 1 194 877 489 | 34 567 | **34 567** |

The circuit works as a **coprocessor**, a helper for a microprocessor (CPU). They talk
through a simple **handshake**:

```
            ┌──────────────────────┐
  A (64) ──►│                      │──► Result (32)
  start  ──►│        SQRT          │──► finished
  reset  ──►│    (generic n=32)    │
  clk    ──►│                      │
            └──────────────────────┘
```

1. The CPU puts **A** on the input and sets **start = 1** ("please compute").
2. The circuit computes for a few clock cycles.
3. The circuit sets **finished = 1** ("the answer is ready").
4. The CPU reads **Result** and sets **start = 0**. The circuit goes back to idle.

---

## 2. The two algorithms

### Algorithm A – Newton's method
Start from a guess and improve it at every step:

```
x_new = ( x + A / x ) / 2          (integer division)
```

- **Starting guess:** `x0 = 2^k − 1`, where `k = ceil(number of bits of A / 2)`. It is always
  slightly *above* the true root (never more than about 2× too big), so the guess only goes down.
- **Stop** when the new guess is no longer smaller than the old one (`x_new ≥ x`). The answer is `x`.
- **A = 0** is handled directly (no division by zero).

> **Why not the handout's stop rule?** The handout says to stop "when two consecutive
> iterations give the same result". For **A = 15** the guess bounces **3 → 4 → 3 → 4…**
> forever and never stops. Our rule ("stop when it stops decreasing") always terminates
> and gives the correct floor value.

- **Pro:** very few steps (maximum **7** for 64-bit inputs).
- **Con:** every step needs a **division**, which is very large and slow in hardware.

### Algorithm B – Non-restoring, bit by bit (Li & Chu, ICCD'96)
Finds the answer **one bit at a time, from the most significant bit**, like long-hand
square root at school. 32 result bits means **32 steps**.

At each step:
1. Bring the **next 2 bits** of A into the remainder **R**.
2. If R ≥ 0, **subtract** (4Z + 1). If R < 0, **add** (4Z + 3). This is the
   "non-restoring" trick: a negative R is not undone, the next step corrects it.
3. The **sign of the new R** gives the next result bit (R ≥ 0 → 1, R < 0 → 0), which is
   appended to **Z**.

Everything except the add/subtract is just **wiring** in hardware:

| In the algorithm | In the hardware |
|---|---|
| `D / 2^(2n−2)` | the top 2 bits of D |
| `D × 4` | shift D left by 2 |
| `R × 4 + those 2 bits` | shift R left by 2 and append the bits |
| `4Z + 1` / `4Z + 3` | `Z & "01"` / `Z & "11"` |
| `Z = 2Z + bit` | shift Z left by 1 and append the bit |

- **Pro:** each step needs only **one adder/subtracter**, so it is small and fast.
- **Con:** always 32 steps.

---

## 3. The five architectures

All five compute the same thing. They differ in **how the work is spread over time and hardware**.

| # | Type | Idea | Style |
|---|---|---|---|
| **1** | Sequential, Newton | one Newton step per clock | behavioral, 1 process |
| **2** | Sequential, non-restoring | one bit per clock, the same small hardware reused 32 times | behavioral, 1 process |
| **3** | Combinational | all 32 steps built side by side, no clock | behavioral, 1 process |
| **4** | Pipelined | Arch 3 with registers between the steps: a new A can enter every clock | behavioral, 1 process |
| **5** | Structural | hand-built datapath (registers, multiplexers, **only one adder/subtracter**) + FSM controller | structural, `port map` |

The project is about the classic **speed vs. size vs. throughput** trade-off.

---

## 4. How we verify a design

Each architecture has its own **testbench** (in `tb/`). A testbench is a VHDL file that
is used only in simulation. It:
- creates the clock and reset,
- plays the role of the CPU (puts A, raises start, waits for finished, reads Result),
- runs **all the required test values in a single simulation**,
- **checks every result automatically** with `assert`: a wrong answer prints `** Error`.

| A | Expected Result |
|---|---|
| 0 | 0 |
| 1 | 1 |
| 7 | 2 |
| 15 | 3 |
| 512 | 22 |
| 5 499 030 | 2 345 |
| 1 194 877 489 | 34 567 |
| 2^64 − 1 *(extra, largest input)* | 4 294 967 295 |

As an extra check, each design was also simulated with **every possible input** for
small sizes (n = 1 … 8, i.e. up to 65 536 inputs) with **0 errors**.

### How to read the waveforms below
Every waveform shows the same signals. To check one computation:
1. Find where **start** goes up. That is the question (look at **A**).
2. Find where **finished** goes up. Read **Result** at that moment.
3. If Result = √A (decimals dropped), the computation is correct.

Before `finished = 1`, Result is still being computed and can be ignored.

---

## 5. Architecture 1 – Sequential Newton

**File:** [`src/sqrt_newton.vhd`](src/sqrt_newton.vhd) · **Testbench:** [`tb/tb_sqrt_newton.vhd`](tb/tb_sqrt_newton.vhd)

### Control (FSM, 3 states)
```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> IDLE : start = 0
    IDLE --> DONE : start = 1 and A = 0  /  x = 0
    IDLE --> COMPUTE : start = 1  /  load A, x = initial guess
    COMPUTE --> COMPUTE : x_new smaller than x  /  x = x_new
    COMPUTE --> DONE : x_new not smaller  /  finished = 1
    DONE --> DONE : start = 1
    DONE --> IDLE : start = 0  /  finished = 0
```
Three states is the minimum: wait for start, iterate, wait for the CPU to release start.

### Example: A = 512
Number of bits of 512 = 10 → k = 5 → starting guess x0 = 2^5 − 1 = **31**

| Step | x | A / x | x_new = (x + A/x) / 2 | Action |
|---|---|---|---|---|
| 1 | 31 | 16 | 23 | 23 < 31 → continue |
| 2 | 23 | 22 | 22 | 22 < 23 → continue |
| 3 | 22 | 23 | 22 | 22 ≥ 22 → **stop, Result = 22** ✓ |

### Simulation: zoom on A = 512
![Arch 1 – zoom on A = 512](docs/images/arch1_newton_zoom_512.png)

What you see: A changes to **512** and start goes up → state **IDLE → COMPUTE** →
**x = 31 → 23 → 22** (one Newton step per clock) → state **DONE**, **finished = 1**,
**Result = 22** ✓.

### Simulation: all tests
![Arch 1 – overview of all tests](docs/images/arch1_newton_overview.png)

All 9 computations in one simulation. Each `finished` pulse shows the correct Result.

**Transcript (ModelSim):**
```
A = 0                     ->  Result = 0            (1 clock cycle)
A = 1                     ->  Result = 1            (2 clock cycles)
A = 7                     ->  Result = 2            (3 clock cycles)
A = 15                    ->  Result = 3            (2 clock cycles)
A = 512                   ->  Result = 22           (4 clock cycles)
A = 5499030               ->  Result = 2345         (5 clock cycles)
A = 1194877489            ->  Result = 34567        (6 clock cycles)
A = 18446744073709551615  ->  Result = 4294967295   (2 clock cycles)
A = 1160772457200947787   ->  Result = 1077391505   (8 clock cycles)  <- worst case
```
No `** Error` line, so all results are correct. The number of cycles **depends on A** (1 to 8).

### Synthesis (Quartus)
| Flow Summary | Fmax |
|---|---|
| ![Arch 1 Flow Summary](docs/images/arch1_quartus_summary.png) | ![Arch 1 Fmax](docs/images/arch1_quartus_fmax.png) |

| Logic elements | Registers | Fmax | Worst-case cycles | Worst-case time |
|---|---|---|---|---|
| **5 071** | 100 | **3.3 MHz** | 8 | 8 / 3.3 MHz ≈ **2.42 µs** |

**Why so big and so slow?** Almost all of the 5 071 logic elements are the
**64 ÷ 32-bit divider**, built in one clock cycle. A divider is a chain of about 64
subtract-and-compare stages, and the signal must ripple through all of them before the
next clock edge (~303 ns), so the clock can only reach 3.3 MHz.

Only **100 registers** are used: copy of A (64) + x (32) + state (3, one-hot) + finished (1).

---

## 6. Architecture 2 – Sequential non-restoring

**File:** [`src/sqrt_seq.vhd`](src/sqrt_seq.vhd) · **Testbench:** [`tb/tb_sqrt_seq.vhd`](tb/tb_sqrt_seq.vhd)

### Datapath (what Quartus builds)
```mermaid
flowchart LR
    A[A input 64 bits] -->|load| D[D register 64 bits<br/>shift left by 2]
    D -->|top 2 bits| SH[R shifted left 2<br/>+ 2 bits of D]
    R[R register 34 bits signed] --> SH
    Z[Z register 32 bits] -->|4Z+1 or 4Z+3| AS
    SH --> AS[ONE adder / subtracter<br/>subtract if R positive<br/>add if R negative]
    AS --> R
    AS -->|not sign bit| Z
    Z --> RES[Result 32 bits]
    CNT[counter 0..31] --> FSM[FSM IDLE / COMPUTE / DONE]
    FSM --> FIN[finished]
```

### Control (FSM)
```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> COMPUTE : start = 1  /  D = A, R = 0, Z = 0, cnt = 0
    COMPUTE --> COMPUTE : cnt not 31  /  one iteration, cnt + 1
    COMPUTE --> DONE : cnt = 31  /  last iteration, finished = 1
    DONE --> IDLE : start = 0  /  finished = 0
```

### Example: the last 5 iterations for A = 512
512 = binary `10 00 00 00 00` (in pairs). Before these steps R = −1 and Z = 0, because all
the upper bits of 512 are 0.

| Iteration (cnt) | 2 bits in | R before | Operation | New R | Bit | Z (binary) | Z |
|---|---|---|---|---|---|---|---|
| 27 | 10 (2) | −1 (< 0) | −1·4 + 2 + (4·0 + 3) | **1** | 1 | 1 | 1 |
| 28 | 00 | 1 (≥ 0) | 1·4 + 0 − (4·1 + 1) | **−1** | 0 | 10 | 2 |
| 29 | 00 | −1 (< 0) | −1·4 + 0 + (4·2 + 3) | **7** | 1 | 101 | 5 |
| 30 | 00 | 7 (≥ 0) | 7·4 + 0 − (4·5 + 1) | **7** | 1 | 1011 | 11 |
| 31 | 00 | 7 (≥ 0) | 7·4 + 0 − (4·11 + 1) | **−17** | 0 | 10110 | **22** ✓ |

### Simulation: one full computation (A = 512)
![Arch 2 – zoom on A = 512](docs/images/arch2_seq_zoom_512.png)

What you see: start goes up → **COMPUTE** → **cnt counts 0 → 31** (exactly **one iteration
per clock**, as required) → **DONE**, finished = 1, **Result = 22** ✓.

### Simulation: the last iterations, where the bits appear
![Arch 2 – last iterations for A = 512](docs/images/arch2_seq_zoom_512_end.png)

The values match the table above: **R = 1, −1, 7, 7, −17** and **Result = 1 → 2 → 5 → 11 → 22**.
Each clock appends one new bit to the result.

### Simulation: all tests
![Arch 2 – overview of all tests](docs/images/arch2_seq_overview.png)

All 8 computations in one simulation, each with the full start → COMPUTE → finished
handshake. At this zoom the Result values are too narrow to read, so they are listed below.

**Transcript:**
```
A = 0                     ->  Result = 0            (33 clock cycles)
A = 1                     ->  Result = 1            (33 clock cycles)
A = 7                     ->  Result = 2            (33 clock cycles)
A = 15                    ->  Result = 3            (33 clock cycles)
A = 512                   ->  Result = 22           (33 clock cycles)
A = 5499030               ->  Result = 2345         (33 clock cycles)
A = 1194877489            ->  Result = 34567        (33 clock cycles)
A = 18446744073709551615  ->  Result = 4294967295   (33 clock cycles)
```
Always **33 cycles** (1 load + 32 iterations), whatever A is.

### Synthesis (Quartus)
| Flow Summary | Fmax |
|---|---|
| ![Arch 2 Flow Summary](docs/images/arch2_quartus_summary.png) | ![Arch 2 Fmax](docs/images/arch2_quartus_fmax.png) |

| Logic elements | Registers | Fmax | Worst-case cycles | Worst-case time |
|---|---|---|---|---|
| **215** | 138 | **240.91 MHz** | 33 | 33 / 240.91 MHz ≈ **137 ns** |

The **138 registers** match the design exactly:
D (64) + R (34) + Z (32) + counter (5) + state (2) + finished (1) = **138**.

R needs **34 bits (n + 2)**. The last test proves it: for A = 2^64 − 1 the final remainder
is 2^33 − 2, which just fits in a 34-bit signed register.

---

## 7. Architecture 3 – Combinational

**Files:** [`src/sqrt_comb.vhd`](src/sqrt_comb.vhd), [`src/sqrt_comb_reg.vhd`](src/sqrt_comb_reg.vhd) · **Testbench:** [`tb/tb_sqrt_comb.vhd`](tb/tb_sqrt_comb.vhd)

- The 32 iterations of Architecture 2 are written as a `for` loop in **one combinational
  process**. Quartus "unrolls" it into **32 add/subtract stages in a chain**.
- **No clock, no FSM, no start/finished:** Result follows A after the propagation delay.
- **Timing wrapper (`sqrt_comb_reg`):** a combinational block has no clock, so Quartus
  cannot give an Fmax for it. The wrapper adds one register before and one after
  (A → reg → sqrt_comb → reg → Result). Its Fmax measures the full delay: **delay ≈ 1 / Fmax**.
  It is used only in Quartus.

### Simulation: all tests
![Arch 3 – overview of all tests](docs/images/arch3_comb_overview.png)

There is no clock, start or finished. **Result changes at the same moment as A**, because the
answer comes straight out of the logic.

**Transcript (ModelSim):**
```
A = 0                     ->  Result = 0
A = 1                     ->  Result = 1
A = 7                     ->  Result = 2
A = 15                    ->  Result = 3
A = 512                   ->  Result = 22
A = 5499030               ->  Result = 2345
A = 1194877489            ->  Result = 34567
A = 18446744073709551615  ->  Result = 4294967295
```
No `** Error`. In addition, every input for n = 1 … 9 was checked with 0 errors.

**Status:** ✅ simulation done · ⏳ Quartus Fmax and resources still to be collected (on the MAX 10 machine).

---

## 8. Architecture 4 – Pipelined

**Files:** [`src/sqrt_pipe.vhd`](src/sqrt_pipe.vhd) · **Testbench:** [`tb/tb_sqrt_pipe.vhd`](tb/tb_sqrt_pipe.vhd)

- Architecture 3's chain of 32 add/subtract stages is cut by a **register after every stage**:
  32 pipeline stages, each holding its own copy of D, R and Z.
- A new A can enter on **every clock cycle**. Each value needs 32 clocks to cross the pipeline
  (**latency = 32**), but once the pipeline is full **one result leaves every clock**
  (**throughput = 1 result / clock**).
- Handshake: `start` = "this A is valid", `finished` = "this Result is valid".
  A **valid bit** (`Vp`) travels through the pipeline next to the data.
- Only the valid bits are reset. The data registers don't need a reset, so `Result` shows
  `X` until the first real value arrives, while `finished` = 0.

### Special test: a new A on every clock
The testbench sends **18 values on 18 consecutive clocks** (the 7 required values plus
11 edge cases such as 2⁶⁴−1, (2³²−1)² and the Newton worst case). For each result it checks
the value **and** that it arrives exactly 32 cycles after its input.

### Simulation: overview
![Arch 4 – overview](docs/images/arch4_pipe_overview.png)

`start` = 1 from 50 ns to 230 ns (18 inputs); `finished` = 1 from 365 ns to 545 ns
(18 results, **no gap**). The output stream has the same shape as the input stream,
shifted by 32 clocks.

### Simulation: input side
![Arch 4 – inputs](docs/images/arch4_pipe_inputs.png)

### Simulation: output side
![Arch 4 – outputs](docs/images/arch4_pipe_outputs.png)

One new result per clock: 0, 1, 2, 3, 22, 2345, 34567, … Two consecutive inputs
(2⁶⁴−2 and (2³²−1)²) both give 4294967295, so `Result` stays the same for two clocks.

### Simulation: the pipeline filling up
![Arch 4 – valid bits](docs/images/arch4_pipe_valid.png)

`Vp` (32 valid bits) is shown as a signed number: −2147483648, −1073741824, … are
`1000…`, `1100…`, `1110…` in binary. **Each clock, one more stage holds valid data.**

**Transcript (ModelSim, end):**
```
A = 0                     ->  Result = 0           (latency 32)
A = 512                   ->  Result = 22          (latency 32)
A = 1194877489            ->  Result = 34567       (latency 32)
...
18 results received on 18 consecutive clock cycles, 0 error(s)
```

**Status:** ✅ simulation done · ⏳ Quartus Fmax and resources

---

## 9. Architecture 5 – Structural (one adder/subtracter)

**Files:** [`src/struct_blocks.vhd`](src/struct_blocks.vhd), [`src/struct_control.vhd`](src/struct_control.vhd),
[`src/sqrt_struct.vhd`](src/sqrt_struct.vhd) · **Testbench:** [`tb/tb_sqrt_struct.vhd`](tb/tb_sqrt_struct.vhd)

Same algorithm as Architecture 2, but built by hand from **elementary blocks** connected with
`port map`, with a separate **control unit**.

| Block | Entity | Width | Role |
|---|---|---:|---|
| Shift register D | `shreg_load2` | 64 | loads A, then shifts left by 2 each iteration |
| Register R | `reg_clr_en` | 34 | partial remainder (signed), cleared on load |
| Shift register Z | `shreg_clr1` | 32 | result, shifts in one new bit per iteration |
| Adder/subtracter | `addsub` | 34 | **the only arithmetic block**: R_shift ± (Z & R_sign & 1) |
| Control unit | `struct_control` | – | FSM IDLE → COMPUTE → DONE + 5-bit down counter |

**Control signals:** `load` (IDLE and start: load A, clear R and Z), `iter` (COMPUTE: all
registers update), `sub` = not sign(R) (1 = subtract, 0 = add), `finished` (state DONE).

**Single adder/subtracter trick:** a − b = a + not(b) + 1. The block computes
`(a & '1') + ((b xor sub) & sub)` and drops the lowest bit, so one adder does both operations.

### Simulation: all tests
![Arch 5 – overview](docs/images/arch5_struct_overview.png)

8 computations, each one `start` pulse → 32 clocks in COMPUTE → one `finished` pulse.

### Simulation: one full computation (A = 512)
![Arch 5 – zoom on A = 512](docs/images/arch5_struct_zoom_512.png)

`load` pulses once, `cnt` counts 31 → 0 during COMPUTE, `iter` stays 1. For the first 27 clocks
the leading zeros of 512 give zero result bits; in the last 5 clocks `Z_q` builds the answer.

### Simulation: the last iterations
![Arch 5 – end of A = 512](docs/images/arch5_struct_zoom_512_end.png)

`Z_q` = 1 → 2 → 5 → 11 → **22** (binary 1, 10, 101, 1011, 10110). `sub` follows the sign of R,
switching the adder between add and subtract. The final R = −17 is the remainder before
correction: −17 + (2·22 + 1) = 28 = 512 − 22².

**Transcript (ModelSim):**
```
A = 0                     ->  Result = 0           (33 clock cycles)
A = 1                     ->  Result = 1           (33 clock cycles)
A = 7                     ->  Result = 2           (33 clock cycles)
A = 15                    ->  Result = 3           (33 clock cycles)
A = 512                   ->  Result = 22          (33 clock cycles)
A = 5499030               ->  Result = 2345        (33 clock cycles)
A = 1194877489            ->  Result = 34567       (33 clock cycles)
A = 18446744073709551615  ->  Result = 4294967295  (33 clock cycles)
```
No `ERROR`. Same results and timing as Architecture 2, as expected.

**Status:** ✅ simulation done · ⏳ Quartus Fmax and resources

---

## 10. Comparison so far

n = 32, MAX 10, Slow 1200 mV 85 °C timing model (worst case)

| Architecture | Logic elements | Registers | Fmax | Worst-case cycles | Worst-case time |
|---|---:|---:|---:|---:|---:|
| 1 – Sequential Newton | 5 071 | 100 | 3.3 MHz | 8 | ≈ 2.42 µs |
| 2 – Sequential non-restoring | **215** | 138 | **240.91 MHz** | 33 | **≈ 137 ns** |
| 3 – Combinational | ⏳ | ⏳ | ⏳ | 0 (pure logic) | ⏳ |
| 4 – Pipelined | ⏳ | ⏳ | ⏳ | latency 32, then 1 result / clock | ⏳ |
| 5 – Structural | ⏳ | ⏳ | ⏳ | 33 | ⏳ |

### What this shows so far
- Newton needs **4× fewer cycles**, but each cycle is **73× longer** because of the
  divider. Overall it is **about 18× slower and 24× bigger** than the bit-by-bit method.
- **Fewer iterations does not mean faster hardware.** What matters is how much logic sits
  inside one clock cycle. The bit-by-bit method wins because each step uses only shifts
  and one adder.

---

## 11. Project status – done and left

### Done ✅
- [x] Quartus project on MAX 10 and ModelSim simulation flow
- [x] **Arch 1 – Newton:** code, testbench, simulation, synthesis, waveforms
- [x] **Arch 2 – Non-restoring sequential:** code, testbench, simulation, synthesis, waveforms
- [x] **Arch 3 – Combinational:** code, timing wrapper, testbench, ModelSim simulation and waveform
- [x] **Arch 4 – Pipelined:** code, special testbench (A changes every clock), ModelSim simulation and
      waveforms: 18 results on 18 consecutive clocks, latency exactly 32, 0 errors
- [x] **Arch 5 – Structural:** elementary blocks + FSM control unit + `port map` top level,
      **one adder/subtracter**, ModelSim simulation and waveforms, 0 errors
- [x] All 5 architectures also checked exhaustively for small n (n = 1 … 8 or 9) with GHDL: 0 errors

### Left to do ⏳
- [ ] **Synthesis of Arch 3, 4, 5** (and Arch 1, 2 again on the final device): Flow Summary,
      Fmax and setup slack with the 50 MHz constraint [`quartus/sqrt_50MHz.sdc`](quartus/sqrt_50MHz.sdc)
- [ ] Final comparison table and conclusion
- [ ] Final report (PDF) with the full VHDL code in the appendix

---

## 12. Repository structure and how to run

```
.
├── README.md                 this file
├── src/                      the circuits (synthesizable VHDL)
│   ├── sqrt_newton.vhd       Arch 1
│   ├── sqrt_seq.vhd          Arch 2
│   ├── sqrt_comb.vhd         Arch 3
│   ├── sqrt_comb_reg.vhd     Arch 3 timing wrapper (Quartus only)
│   ├── sqrt_pipe.vhd         Arch 4
│   ├── struct_blocks.vhd     Arch 5 elementary blocks (registers, shift registers, adder/subtracter)
│   ├── struct_control.vhd    Arch 5 control unit (FSM)
│   └── sqrt_struct.vhd       Arch 5 top level (port map)
├── tb/                       testbenches (simulation only, never synthesized)
│   ├── tb_sqrt_newton.vhd
│   ├── tb_sqrt_seq.vhd
│   ├── tb_sqrt_comb.vhd
│   ├── tb_sqrt_pipe.vhd      special test: a new A on every clock cycle
│   └── tb_sqrt_struct.vhd
├── quartus/
│   └── sqrt_50MHz.sdc        timing constraint: 50 MHz clock
└── docs/
    ├── CODE_GUIDE.md         how every file works + theory
    └── images/               waveforms and Quartus screenshots used in this README
```

### Simulate (ModelSim Transcript window)
```tcl
cd <path to this folder>
vlib work
vcom src/sqrt_seq.vhd tb/tb_sqrt_seq.vhd       # or sqrt_newton / sqrt_comb / sqrt_pipe
# Arch 5: vcom src/struct_blocks.vhd src/struct_control.vhd src/sqrt_struct.vhd tb/tb_sqrt_struct.vhd
vsim work.tb_sqrt_seq
add wave -radix unsigned sim:/tb_sqrt_seq/*
run -all
```
The Transcript prints one line per test. Any wrong result prints `** Error`.

Save a waveform as a picture (white background, PostScript):
```tcl
write wave -start 0ns -end 3005ns arch2_seq_overview.ps
```

### Synthesize (Quartus Prime Lite)
1. Create a project for **MAX 10 – 10M50DAF484C6GES** and add the files from `src/`.
2. Right-click the architecture file → **Set as Top-Level Entity**.
   For Arch 3, use `sqrt_comb_reg`.
3. **Start Compilation**, then read **Flow Summary** and
   **Timing Analyzer → Slow 1200mV 85C Model → Fmax Summary**.

No FPGA board is needed: all results come from simulation and from synthesis and timing analysis.

---

### Reference
Yamin Li and Wanming Chu, *"A New Non-Restoring Square Root Algorithm and Its VLSI
Implementations"*, ICCD'96, International Conference on Computer Design.
