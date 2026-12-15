# Code Guide – How Every File Works and the Theory Behind It

This guide explains **every VHDL file** in the project: the math it implements, why it is
correct, and what each part of the code does in hardware. Read it next to the source files
in [`src/`](../src) and [`tb/`](../tb).

**Contents**
1. [Common ground: the problem and the interface](#1-common-ground)
2. [Theory A – Newton's method](#2-theory-a--newtons-method)
3. [Theory B – The non-restoring algorithm](#3-theory-b--the-non-restoring-algorithm)
4. [`sqrt_newton.vhd` – Architecture 1](#4-sqrt_newtonvhd--architecture-1-sequential-newton)
5. [`sqrt_seq.vhd` – Architecture 2](#5-sqrt_seqvhd--architecture-2-sequential-non-restoring)
6. [`sqrt_comb.vhd` and `sqrt_comb_reg.vhd` – Architecture 3](#6-sqrt_combvhd-and-sqrt_comb_regvhd--architecture-3-combinational)
7. [`sqrt_pipe.vhd` – Architecture 4](#7-sqrt_pipevhd--architecture-4-pipelined)
8. [`struct_blocks.vhd`, `struct_control.vhd`, `sqrt_struct.vhd` – Architecture 5](#8-architecture-5--structural)
9. [The testbenches](#9-the-testbenches)
10. [VHDL techniques used, and why](#10-vhdl-techniques-used-and-why)
11. [Summary: one algorithm, five hardware trade-offs](#11-summary)

---

## 1. Common ground

### The problem
Compute the **integer square root**: `Result = floor(sqrt(A))`, the largest integer whose
square is ≤ A.

| Signal | Width (n = 32) | Meaning |
|---|---:|---|
| `A` | 2n = 64 bits | the number |
| `Result` | n = 32 bits | its integer square root |

Why n bits are enough for the result: A < 2^(2n), so sqrt(A) < 2^n, so the root fits in n bits.

### The generic `n`
Every entity has `generic (n : positive := 32)`. All widths are written in terms of `n`
(`2*n-1 downto 0`, `n+1 downto 0` …), so the same code works for any size. We use this to
test the designs **exhaustively** with small n (every possible input for n = 1 … 8) and
then use n = 32 for the real design.

### The coprocessor interface (Architectures 1, 2, 4, 5)
```
clk, reset (asynchronous, active high), start, A  →  [ sqrt ]  →  Result, finished
```
The handshake works like a microprocessor talking to a coprocessor:

1. The processor puts A on the bus and sets `start = 1`.
2. The circuit computes. When `Result` is valid it sets `finished = 1`.
3. The processor reads `Result` and sets `start = 0`.
4. The circuit sets `finished = 0` and is ready for a new A.

Architecture 3 has no clock, so it has no `start`/`finished`. Architecture 4 uses the same
ports with a slightly different meaning (see section 7).

---

## 2. Theory A – Newton's method

### Where the formula comes from
We want the x that solves f(x) = x² − A = 0. Newton's method improves a guess x by
following the tangent line of f down to zero:

```
x_new = x − f(x) / f'(x) = x − (x² − A) / (2x) = (x + A/x) / 2
```

In integers: `x_new = floor( (x + floor(A / x)) / 2 )`.

### Why it converges to floor(sqrt(A)) from above
- By the arithmetic–geometric mean inequality, (x + A/x)/2 ≥ sqrt(A) for any x > 0. So after
  one step the estimate is **never below the root** (taking floors keeps it ≥ floor(sqrt(A))).
- While x > floor(sqrt(A)), A/x < x, so the new value is smaller than x: the sequence
  **decreases**.
- A decreasing sequence of integers that never goes below floor(sqrt(A)) must reach it.

### The stop rule
Stop as soon as **x_new ≥ x**; the result is x.

The handout suggests stopping when two consecutive results are equal. That rule **never
stops** for some inputs. Example A = 15: from x = 3, A/x = 5 and (3+5)/2 = 4; from x = 4,
A/x = 3 and (4+3)/2 = 3. The sequence alternates 3, 4, 3, 4… forever. "Stop when it no
longer decreases" always stops, and it stops on the right value (3).

### The initial guess
`x0 = 2^k − 1` with `k = ceil(bitlength(A) / 2)`.

- If A has b bits, then A < 2^b ≤ 2^(2k), so sqrt(A) < 2^k and **x0 = 2^k − 1 ≥ floor(sqrt(A))**.
  The guess starts at or above the root, as required.
- A ≥ 2^(b−1) ≥ 2^(2k−2), so sqrt(A) ≥ 2^(k−1). The guess is **less than twice the root**,
  which is close enough for fast convergence.
- k ≤ n, so x0 always fits on n bits.
- In hardware, x0 is simply **k ones**: no arithmetic needed.

### Example: A = 512 (binary 10 0000 0000, 10 bits → k = 5, x0 = 31)
| Step | x | A / x | (x + A/x) / 2 | Decision |
|---|---:|---:|---:|---|
| 1 | 31 | 16 | 23 | 23 < 31 → continue |
| 2 | 23 | 22 | 22 | 22 < 23 → continue |
| 3 | 22 | 23 | 22 | 22 ≥ 22 → **stop, Result = 22** |

1 load cycle + 3 iterations = **4 clock cycles**, as in the simulation.

**Worst case for n = 32:** 7 iterations, so 8 clock cycles. Reached for example by
A = 1160772457200947787 → 1077391505 (found by searching, and tested in the testbench).

**The catch:** each iteration needs a **64-bit by 32-bit division**, which is a huge
circuit in hardware. That's why Architecture 1 is big and slow per cycle.

---

## 3. Theory B – The non-restoring algorithm

(Li & Chu, *A New Non-Restoring Square Root Algorithm*, ICCD'96.)

### The idea: like long division, two bits at a time
Square roots can be computed **digit by digit**, as in pencil-and-paper long division.
In binary, each result bit corresponds to **two bits of A**:

- Take A two bits at a time, starting from the left.
- At each step, decide if the next bit of the result is 1 or 0.
- After i steps, Z holds the root of the first 2i bits of A.

Three quantities are kept:

| Variable | Width | Meaning |
|---|---:|---|
| `D` | 2n | the bits of A not yet used, pushed to the left |
| `R` | n + 2, **signed** | the partial remainder |
| `Z` | n | the partial root, built one bit per step |

### Restoring version first (easier to understand)
At each step, with the next 2 bits `dd` of A:

1. Bring the bits in: `R_shift = 4·R + dd`.
2. Try to set the new bit to 1. The new root would be 2Z + 1, and the square grows by
   (2Z+1)² − (2Z)² = 4Z + 1, so compute `T = R_shift − (4Z + 1)`.
3. If T ≥ 0: the bit is **1**, R = T, Z = 2Z + 1.
   If T < 0: the bit is **0**, **restore** R = R_shift, Z = 2Z.

Restoring costs time and logic (an extra add or a multiplexer).

### Non-restoring: skip the restore
If T was negative, we **keep the negative remainder** and correct it in the next step.
Let R_neg = R_shift − (4Z+1) < 0, with Z_new = 2Z. The next restoring step would compute:

```
4·(R_neg + 4Z + 1) + dd − (4·Z_new + 1)
  = 4·R_neg + dd + 16Z + 4 − 8Z − 1
  = 4·R_neg + dd + (4·Z_new + 3)
```

So with a negative remainder, the next step **adds 4Z + 3** instead of subtracting 4Z + 1.
The result is the same, but with no restore. One rule for every step:

```
R_shift = 4·R + (next 2 bits of A)
if R ≥ 0 :  R_new = R_shift − (4Z + 1)
else     :  R_new = R_shift + (4Z + 3)
Z_new = 2·Z + (1 if R_new ≥ 0 else 0)
```

Each step costs **one addition or subtraction**, chosen by the sign of R.

### The hardware rewrite (no multiplication, only wiring)
| Math | Hardware | Cost |
|---|---|---|
| D / 2^(2n−2) (next 2 bits) | the 2 MSBs of D | wires |
| D · 4 | D shifted left by 2 | wires |
| 4R + dd | `R(n-1 downto 0) & dd` | wires |
| 4Z + 1 | `Z & "01"` | wires |
| 4Z + 3 | `Z & "11"` | wires |
| 2Z + bit | `Z(n-2 downto 0) & bit` | wires |
| bit = (R_new ≥ 0) | `not R_new(sign bit)` | 1 inverter |

Everything except the add/subtract is **free wiring**. That's why the algorithm is so
efficient in hardware.

### Why R needs n + 2 bits
The remainder of an exact step is at most 2Z (because (Z+1)² − Z² = 2Z + 1). With Z < 2^n,
the magnitude needs n + 1 bits, plus 1 sign bit: **n + 2 bits**. For A = 2^64 − 1 the final
remainder is 2^33 − 2, which really needs 34 bits.

### The final remainder
At the end, if R ≥ 0 it is the true remainder A − Z². If R < 0, the true remainder is
R + (2Z + 1). The circuits only output Z, so no correction is needed, but this formula is
a good check in the waveforms.

### Small worked example: n = 4, A = 200 (binary 11 00 10 00), expected 14
| Step | Next 2 bits | R_shift | Operation | R_new | Z (binary) |
|---|---|---:|---|---:|---|
| 1 | 11 | 3 | − (4·0+1) = −1 | 2 | 0001 = 1 |
| 2 | 00 | 8 | − (4·1+1) = −5 | 3 | 0011 = 3 |
| 3 | 10 | 14 | − (4·3+1) = −13 | 1 | 0111 = 7 |
| 4 | 00 | 4 | − (4·7+1) = −29 | −25 | 1110 = **14** ✓ |

Final R = −25 is negative, so the true remainder is −25 + (2·14+1) = 4 = 200 − 196 ✓.

For A = 512 with n = 32 the waveforms show both cases: R becomes negative, and the next
step adds (`sub = 0`) instead of subtracting.

**Always exactly n steps**, whatever A is. The timing is fully predictable, unlike Newton.

---

## 4. `sqrt_newton.vhd` – Architecture 1 (sequential Newton)

**Theory:** section 2. **One Newton iteration per clock.**

### Registers
| Signal | Width | Role |
|---|---:|---|
| `Areg` | 64 | copy of A, so A can change during the computation |
| `x` | 32 | current estimate, connected to `Result` |
| `state` | 3 states | IDLE, COMPUTE, DONE |
| `fin` | 1 | drives `finished` |

### The FSM, state by state
**IDLE** – waits for `start = 1`, then in one clock:
- copies A into `Areg`;
- **A = 0:** sets x = 0 and goes directly to DONE. This avoids a division by zero (A/0)
  in the next state.
- **otherwise:** finds the leading one of A with a `for` loop (the last `i` with `A(i) = '1'`
  wins, giving the highest '1'). This loop synthesizes to a **priority encoder**.
  Then `k := (msb + 2) / 2`, which equals ceil((msb+1)/2), and builds `x0` = k ones with a
  second loop. This loop synthesizes to a **thermometer decoder**.

**COMPUTE** – one iteration per clock:
```vhdl
q := Areg / resize(x, 2*n);                       -- A / x       → 64-bit divider
s := resize(x, 2*n+1) + resize(q, 2*n+1);         -- x + A/x     → 65 bits, no overflow
y := s(2*n downto 1);                             -- / 2         → just drop the LSB
if y >= resize(x, 2*n) then  fin <= '1'; state <= DONE;   -- stop rule
else                         x <= y(n-1 downto 0);         -- next estimate
```
- `s` has one more bit than its operands so the sum can't overflow.
- Dividing by 2 = **taking bits 2n downto 1**. No hardware.
- When the loop stops, `x` already holds the answer, so `Result` is ready immediately.

**DONE** – holds `Result` and `finished = 1` until `start = 0`, then returns to IDLE.

### What Quartus builds, and why it is slow
The `/` operator synthesizes to a **full combinational array divider**: about 32 rows of
64-bit subtract-and-select. That's why this design uses **~5,000 logic elements** and runs
at only **~3.3 MHz** on MAX 10: the whole divider must settle within one clock period.
It needs few cycles (≤ 8) but each cycle is very long.

---

## 5. `sqrt_seq.vhd` – Architecture 2 (sequential non-restoring)

**Theory:** section 3. **One iteration per clock, n = 32 iterations.**

### Registers
| Signal | Width | Role |
|---|---:|---|
| `D` | 64 | A, shifted left by 2 each clock |
| `R` | 34 (signed) | partial remainder |
| `Z` | 32 | partial root, connected to `Result` |
| `cnt` | 0 … 31 (5 bits) | iteration counter |
| `state`, `fin` | – | FSM and `finished` |

### The FSM
**IDLE** – on `start = 1`: `D <= A`, `R <= 0`, `Z <= 0`, `cnt <= 0`, go to COMPUTE.

**COMPUTE** – the iteration, written exactly as the theory table in section 3:
```vhdl
R_shift := R(n-1 downto 0) & signed(D(2*n-1 downto 2*n-2));  -- 4R + next 2 bits
if R(R'high) = '0' then                                       -- sign bit 0 → R ≥ 0
  R_new := R_shift - signed(Z & "01");                        -- − (4Z+1)
else
  R_new := R_shift + signed(Z & "11");                        -- + (4Z+3)
end if;
R <= R_new;
Z <= Z(n-2 downto 0) & (not R_new(R_new'high));              -- 2Z + (R_new ≥ 0)
D <= D(2*n-3 downto 0) & "00";                               -- D·4
```
- `R(n-1 downto 0)` drops the 2 top bits of R before shifting. This is safe because R
  always fits (section 3, width argument).
- `Z & "01"` is n + 2 bits wide, the same as R, so the subtraction lines up with no resize.
- `R_shift` and `R_new` are **variables**: they are intermediate wires inside the same clock
  cycle, not registers.
- On the last iteration (`cnt = n−1`), `fin <= '1'` is set **on the same clock edge** as the
  last Z update, so `Result` and `finished` become valid together.

**DONE** – holds the result until `start = 0`.

### Timing
1 load cycle + 32 iterations = **33 clock cycles** for every A.

### What Quartus builds
One 34-bit adder/subtracter, three registers (64 + 34 + 32 bits), a 5-bit counter and a
small FSM: **~215 LEs, ~138 registers**. The longest path is only one 34-bit add, so it runs
at **~241 MHz** on MAX 10. Total time ≈ 33 × 4.15 ns ≈ 137 ns, about **18× faster than
Newton** while being about **24× smaller**.

---

## 6. `sqrt_comb.vhd` and `sqrt_comb_reg.vhd` – Architecture 3 (combinational)

### `sqrt_comb.vhd`
The **same iteration** as Architecture 2, but inside a `for` loop in a **combinational
process** (`process (A)`), with variables only:

```vhdl
process (A)
  ...
begin
  D := unsigned(A);  R := 0;  Z := 0;
  for i in n-1 downto 0 loop
    -- same R_shift / R_new / Z / D lines as Architecture 2
  end loop;
  Result <= std_logic_vector(Z);
end process;
```

**How this becomes hardware:** a `for` loop in VHDL is not "executed" by the circuit.
Synthesis **unrolls** it: 32 copies of the iteration, each one feeding the next. The result
is a **chain of 32 add/subtract stages** with no registers.

- **No clock, no FSM, no start/finished.** When A changes, Result changes after the
  propagation delay through 32 stages.
- **Sensitivity list `(A)`:** A is the only input, so the process re-evaluates whenever A
  changes.
- Variables, not signals, are used inside the loop because each stage must see the value
  computed by the previous stage **immediately**. A signal would only update at the end of
  the process.
- Not every stage needs the full width: early stages only have a few meaningful bits of Z.
  Quartus removes the constant bits automatically.

### `sqrt_comb_reg.vhd` – the timing wrapper (Quartus only)
The Timing Analyzer measures **register-to-register** paths. A pure combinational block has
none, so Quartus can't give it an Fmax. The wrapper adds:
```
A → [64-bit register] → sqrt_comb → [32-bit register] → Result
```
The only register-to-register path is now the full combinational chain, so
**propagation delay ≈ 1 / Fmax**. When reporting resources, subtract the 96 wrapper registers
(64 + 32). Use `sqrt_comb_reg` as the top level in Quartus, and `sqrt_comb` in simulation.

---

## 7. `sqrt_pipe.vhd` – Architecture 4 (pipelined)

### The idea
Architecture 3 is a chain of 32 stages that one A has to cross. While A goes through
stage 20, stages 1 to 19 are idle. **Pipelining** puts a register after every stage, so
**32 different A values can be in the chain at the same time**, each in a different stage.

Car-wash analogy: one car takes 32 minutes to go through 32 stations, but a new car can
enter every minute, so one clean car leaves every minute.

| Quantity | Value |
|---|---|
| Latency (time for one A) | 32 clock cycles |
| Throughput | **1 result per clock cycle** |
| Clock period | about the delay of **one** stage (like Architecture 2) |

### Registers
```vhdl
type d_array is array (1 to n) of unsigned(2*n-1 downto 0);   -- D of each stage
type r_array is array (1 to n) of signed(n+1 downto 0);       -- R of each stage
type z_array is array (1 to n) of unsigned(n-1 downto 0);     -- Z of each stage
signal Dp : d_array;  signal Rp : r_array;  signal Zp : z_array;
signal Vp : std_logic_vector(1 to n);                         -- valid bit of each stage
```
Index i = **output register of stage i**. Each stage needs its own copy of D, R and Z,
because each stage works on a different A.

### The clocked process
```vhdl
for i in 0 to n-1 loop
  if i = 0 then  D := A;  R := 0;  Z := 0;  V := start;      -- stage 1 takes the input
  else           D := Dp(i); R := Rp(i); Z := Zp(i); V := Vp(i); -- others take the previous stage
  end if;
  -- the same non-restoring iteration as Architectures 2 and 3
  Rp(i+1) <= R_new;  Zp(i+1) <= ...;  Dp(i+1) <= ...;  Vp(i+1) <= V;
end loop;
```
On every rising edge, **all 32 stages compute in parallel**: stage i+1 reads the register
of stage i and writes its own register. The loop is unrolled into 32 stages, like
Architecture 3, but now every assignment `Rp(i+1) <= …` is a **register** because it is in
a clocked process and assigns a signal.

### The valid bit `Vp`: what `start` and `finished` mean here
In a pipeline, `start` and `finished` can't be a request/answer handshake, because A changes
every clock. They become:
- `start` = "**the A on the bus this cycle is a real operand**" (input valid);
- `finished` = "**`Result` this cycle is a real answer**" (output valid).

A valid bit travels through `Vp(1) … Vp(n)` together with the data, so
`finished = Vp(n)` is 1 exactly 32 clocks after `start` was 1, for the same operand. If
`start` has gaps, the gaps travel down the pipeline too: these are called "bubbles".

### Only `Vp` is reset
The data registers have **no reset**. They don't need one, because garbage data is harmless
while its valid bit is 0. This saves ~4,000 reset connections. In simulation, the data
registers show `X` until real data arrives, while `finished = 0`.

### Size
32 stages × (64 + 34 + 32 + 1) bits ≈ 4,192 register bits in theory. Quartus removes many,
because early stages hold constant zeros in Z and later stages no longer need the used-up
bits of D. Pipelining **trades area for throughput**.

### A detail: `unsigned'(Z & "01")`
With the array types declared in this file, `Z & "01"` became ambiguous for the compiler
(several `&` operators could match). The **type qualification** `unsigned'( … )` tells it
which one to use. It doesn't change the hardware.

---

## 8. Architecture 5 – Structural

The handout asks for a datapath built from **elementary blocks** with **only one
adder/subtracter**, plus a separate control unit. The algorithm is Architecture 2's, but
each piece of hardware is now written by hand and connected with `port map`.

Compile order: `struct_blocks.vhd` → `struct_control.vhd` → `sqrt_struct.vhd`.

### `struct_blocks.vhd` – the four elementary blocks

**`reg_clr_en`** – w-bit register with synchronous clear and enable (used for **R**)
```
clr = 1  →  q <= 0          (clear has priority)
en  = 1  →  q <= d
else     →  q keeps its value
```

**`shreg_load2`** – w-bit register, load or shift left by 2 (used for **D**)
```
load  = 1  →  q <= d                      (load A)
shift = 1  →  q <= q(w-3 downto 0) & "00" (D · 4)
```

**`shreg_clr1`** – w-bit shift register with serial input (used for **Z**)
```
clr   = 1  →  q <= 0
shift = 1  →  q <= q(w-2 downto 0) & bit_in   (Z = 2Z + bit)
```
The `if w > 1` guard keeps the code valid for w = 1 (`q(w-2 downto 0)` would be an
illegal range). This allows exhaustive testing from n = 1.

**`addsub`** – the **only arithmetic block**: one w-bit adder used for both + and −.

Theory: in two's complement, a − b = a + (not b) + 1. So the block needs to:
1. invert b when subtracting: `b_x <= b xor (b'range => sub)`
   (XOR with 1 inverts, XOR with 0 passes through);
2. add 1 when subtracting: a **carry-in** equal to `sub`.

`numeric_std` has no carry-in, so the code uses a trick to force a single adder:
```vhdl
sum <= unsigned(a & '1') + unsigned(b_x & sub);   -- w+1 bits
s   <= sum(w downto 1);                           -- drop the extra LSB
```
The extra LSB is `1 + sub`. When `sub = 1`, 1 + 1 = 10 in binary, which produces a **carry
of 1 into bit 1**: exactly the "+1" needed. When `sub = 0`, 1 + 0 = 1, no carry. The LSB is
then thrown away. Result: **one (w+1)-bit carry chain** does both operations.
The `ghdl --synth` netlist confirms a single adder in the datapath.

### `struct_control.vhd` – the control unit
FSM: **IDLE → COMPUTE (n clocks) → DONE → IDLE**, plus a down-counter `cnt`
(n−1 → 0) for the remaining iterations.

Outputs are **decoded from the state** (Moore-style, except `load`, which also uses
`start`):

| Output | Equation | Effect on the datapath |
|---|---|---|
| `load` | IDLE and start = 1 | D ← A, R ← 0, Z ← 0 |
| `iter` | state = COMPUTE | all three registers update (one iteration) |
| `finished` | state = DONE | Result is valid |

The counter belongs to the **control unit**, not the datapath. The rule "one adder" is about
the datapath arithmetic. A 5-bit decrementer for sequencing is part of the FSM, like the
counter in Architecture 2.

### `sqrt_struct.vhd` – the top level (how the blocks are wired)
```
                  ┌──────────── control unit ────────────┐
   start ───────► │  IDLE → COMPUTE (×32) → DONE          │──► finished
                  └──────┬──────────────┬─────────────────┘
                       load            iter
                         ▼              ▼
  A ──► [ reg_D 64 ] ─── 2 MSBs ──┐
                                   ▼
        [ reg_R 34 ] ─ R(31..0) ─► R_shift = R(31..0) & D(63..62) ──► a ┐
              ▲  │                                                     │
              │  └─ sign ─► sub = not sign;  op = Z & sign & '1' ──► b ┤ addsub ─► R_new
              │                                                  sub ─┘   │
              └──────────────────────────────────────────────────────────┘
        [ reg_Z 32 ] ◄── z_bit = not sign(R_new) ──────────────────────────┘
              └──► Result
```
The wiring tricks are compact:
- `op <= Z_q & R_q(n+1) & '1'`: the two lowest bits are `sign & '1'`. When R ≥ 0 (sign = 0)
  this gives `Z & "01"` = 4Z + 1; when R < 0 (sign = 1) it gives `Z & "11"` = 4Z + 3.
  **The sign bit itself selects the operand, with no multiplexer.**
- `sub <= not R_q(n+1)`: subtract when R ≥ 0, add when R < 0.
- `z_bit <= not R_new(n+1)`: the new result bit.

### Timing and size
- 1 load + 32 iterations = **33 cycles**, the same as Architecture 2 (same algorithm).
- Registers by design: 64 (D) + 34 (R) + 32 (Z) + 5 (counter) + 2 (state) = **137**.
- Architectures 2 and 5 are the same circuit described two ways: behaviorally (Quartus
  decides the structure) and structurally (the designer decides it).

---

## 9. The testbenches

All testbenches are **simulation only**: they have no ports and are never synthesized.

### Shared parts
- **Clock:** `clk <= not clk after CLK_PERIOD/2 when not sim_done else '0';`
  10 ns period. When `sim_done` becomes true the clock stops, so `run -all` ends by itself.
- **Reset:** held high for 3 clock periods at the start.
- **`to_dec` function:** VHDL's `integer` is only 32 bits (signed), so it can't print
  64-bit numbers. `to_dec` converts an `unsigned` of any width to a decimal string by
  repeated **long division by 10**, done bit by bit.
- **Self-checking:** every result is compared to the expected value with
  `assert … report "ERROR …" severity error`. A wrong result prints an error in the
  Transcript, so you don't need to inspect waveforms to know it works.

### `tb_sqrt_seq.vhd`, `tb_sqrt_struct.vhd`, `tb_sqrt_newton.vhd` (sequential designs)
A procedure `compute(a_val, expected)` plays the **microprocessor**:
1. puts A on the bus and sets `start = 1`;
2. waits clock by clock until `finished = 1`, **counting the cycles**;
3. checks Result and prints `A = … -> Result = … (N clock cycles)`;
4. sets `start = 0` and waits for `finished = 0` (end of the handshake).

It's called for the 7 required values in **one simulation**, plus 2^64 − 1 (largest input).
The Newton testbench also tests the **worst-case input** (8 cycles). The struct testbench
is the seq one with the entity name changed.

### `tb_sqrt_comb.vhd` (combinational)
No clock or handshake: apply A, **wait 10 ns** for the logic to settle, check Result, then
move to the next value every 20 ns.

### `tb_sqrt_pipe.vhd` (pipeline, the special test)
- **18 test vectors** stored as hex constants (A and expected root): the 7 required values,
  edge cases (2^64 − 1, 2^62, (2^32−1)², (2^32−1)² − 1, the Newton worst case) and
  5 random values. Hex is used because these numbers don't fit in a VHDL `integer`.
- **Stimulus process:** applies a **new A on every clock** with `start = 1` for 18
  consecutive cycles, recording the cycle number of each input in `in_cycle(k)`.
- **Checker process:** runs **in parallel**. On each clock where `finished = 1`, it takes
  the next expected value and checks:
  1. the **value** is correct;
  2. the **latency** is exactly n = 32 cycles (`cycle − in_cycle(k)`).
- Inputs are changed and outputs read on the **falling edge**, half a period away from the
  rising edge where the registers capture. This avoids any race in simulation.
- It ends by printing `18 results received on 18 consecutive clock cycles, 0 error(s)`.

### Extra verification (not in the repo's testbenches)
All five designs were also simulated with GHDL for **every possible input** at small sizes
(n = 1 … 8, n = 1 … 9 for Architecture 3), with 0 errors. Because the code is generic in n,
this is strong evidence that n = 32 is correct too.

---

## 10. VHDL techniques used, and why

| Technique | Where | Why |
|---|---|---|
| `generic (n)` | all files | one code for every size; small-n exhaustive tests |
| `numeric_std` (`signed`, `unsigned`) | all | real arithmetic types; `std_logic_arith` is non-standard |
| **signed** R | 2, 3, 4, 5 | the remainder can be negative; its MSB is the sign |
| variables inside a process | 1, 2, 3, 4 | intermediate wires within one clock cycle |
| signals in a clocked process | all sequential | become registers |
| FSM with an enumerated type | 1, 2, 5 | readable states; Quartus picks the encoding |
| asynchronous reset | all sequential | standard style: `if reset = '1' … elsif rising_edge(clk)` |
| `for` loop (unrolled) | 1 (encoders), 3, 4 | describes n copies of hardware compactly |
| concatenation `&` | everywhere | multiplications/divisions by powers of 2 become wiring |
| `resize` | 1 | widen operands so additions can't overflow |
| arrays of vectors | 4 | one register bank per pipeline stage |
| type qualification `unsigned'(…)` | 4 | removes an operator ambiguity |
| `entity work.x` + `port map` | 3 wrapper, 5 | structural description, direct instantiation |
| `xor` with a replicated bit | 5 | conditional inversion for the subtracter |
| `assert … report` | testbenches | self-checking simulation |

---

## 11. Summary

| Arch | File(s) | Algorithm | Clock cycles | What limits speed | Size |
|---|---|---|---|---|---|
| 1 | `sqrt_newton.vhd` | Newton | 2 … 8 (data dependent) | a 64-bit **divider** in one cycle | very large |
| 2 | `sqrt_seq.vhd` | non-restoring | 33 (fixed) | one 34-bit adder | very small |
| 3 | `sqrt_comb.vhd` (+ `_reg`) | non-restoring, unrolled | 0 (pure logic) | 32 adders in a chain | medium, no registers |
| 4 | `sqrt_pipe.vhd` | non-restoring, unrolled + registers | latency 32, **1 result / clock** | one adder per stage | large (many registers) |
| 5 | `struct_*.vhd`, `sqrt_struct.vhd` | non-restoring, structural | 33 (fixed) | one 34-bit adder | very small |

The main lessons:
1. **Fewer iterations isn't the same as faster hardware.** Newton needs 4× fewer
   iterations but each one contains a divider, so it ends up much slower.
2. **The same algorithm can be built in several ways:** in time (Architecture 2: one stage
   reused 32 times), in space (Architecture 3: 32 stages, no clock), or both
   (Architecture 4: 32 stages with registers, maximum throughput).
3. **Behavioral and structural descriptions** (Architectures 2 and 5) can produce the same
   circuit. Structural gives the designer exact control, for example guaranteeing a
   single adder.
