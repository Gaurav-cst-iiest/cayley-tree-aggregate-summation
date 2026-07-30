# Aggregate Summation on a Cayley Tree (Bit-Serial, One Universal Cell)

A minimal, fully synchronous Verilog implementation of **aggregate summation over an
order-2, height-3 Cayley tree** (10 nodes). Every node in the tree — leaf, intermediate,
and root — is the **same cell** (`node.v`). There is **no separate leaf logic and no glue
logic outside the nodes**: the final sum ends up in the root's own memory register.

```
            ROOT
          /   |   \
        I1    I2    I3          level 1 : intermediates
       /  \  /  \  /  \
     L1  L2 L3  L4 L5  L6       level 2 : leaves (operands)
```

Each of the 9 operands is loaded into a 5-bit memory. Values stream out **LSB-first**,
are added bottom-up through the tree, and the aggregate `S = Σ operands` shifts into the
root's 12-bit result register.

---

## How it works

### One universal cell (`node.v`)

Every node has exactly the same hardware: a shift-register **memory**, four one-bit flags
(**state, C1, C2, start**), and one small combinational block. A node differs from its
neighbours only by *tie-offs* and two parameters — never by different gates:

| Role | `IS_ROOT` | `START0` | Inputs `l / r / s` | Memory holds |
|------|:---------:|:--------:|--------------------|--------------|
| **Leaf** | 0 | 1 | tied to `0` (no children) | its operand; streams out |
| **Intermediate** | 0 | 0 | two child states / own mem bit | its operand; streams out |
| **Root** | 1 | 0 | the three intermediate states | **the result** (sum shifts in) |

A leaf is just the universal cell with both children tied to `0`. With `l = r = 0` the
adder degenerates to a pass-through (its carries can never leave `0`), so a leaf simply
emits its own stored bits — no special leaf circuit needed.

### The compute block (a bit-serial carry-save adder)

Each active cell adds up to three input bits plus two stored carries. With
`Total = l + r + s + C1 + 2·C2` (range 0..6):

```
state = l ^ r ^ s ^ C1
C1    = MAJ(l,r,s) ^ (C1 & (l ^ r ^ s)) ^ C2
C2    = (l & r & s & C1) | (C2 & MAJ) | (C1 & C2 & (l | r | s))
MAJ(a,b,c) = (a&b) | (b&c) | (a&c)
```

Two carry bits (`C1`, `C2`) are required because a node can sum three inputs plus incoming
carries, exceeding what a single carry bit can hold.

### Control: the `start` ripple

`start` is the only control signal. Leaves are active from reset (`START0 = 1`). Each clock
it ripples up one level: `start_out = start | l_start | r_start | s_start`. The design is
fully synchronous two-phase — every cell reads its neighbours' **current** registers and
commits on the clock edge.

### Timing

Run **`CYCLES = 2 + RESW = 14`** clocks after reset. The root is active for exactly `RESW`
cycles, so sum bit *i* lands in result bit *i*. After that, `result` holds `Σ operands`,
LSB at bit 0.

---

## Files

| File | Purpose |
|------|---------|
| `node.v` | The one universal Cayley-tree cell (leaf = intermediate = root). |
| `cayley_sum.v` | Top module: wires 6 leaves + 3 intermediates + 1 root. No external collector. |
| `tb_cayley_sum.v` | Testbench: 6 vectors, prints `PASS`/`FAIL` and `ALL PASS`. |
| `model_uni.py` | Cycle-accurate Python oracle (matches the RTL bit-for-bit). |
| `Algorithm_and_Procedures.txt` | Boolean derivation of the compute block and flags. |
| `Aggregate_Summation_Algorithm.txt` | Full algorithm description. |
| `Full_Cycle_Trace.txt` | Worked clock-by-clock trace. |
| `Cayley_Tree_Visualization.html` | Interactive diagram of the tree. |
| `Cayley_Tree_Summation.pdf` / `.ipe` | Figure of the architecture. |

---

## Running it

### Python oracle (no tools needed)

```bash
python model_uni.py
```

Expected output ends with `ALL PASS`.

### Simulation — Icarus Verilog

```bash
iverilog -o sim tb_cayley_sum.v cayley_sum.v node.v
vvp sim
```

### Simulation / synthesis — Vivado (Tcl console)

```tcl
cd {C:/Users/you/path/Cayley tree aggregate summation}
read_verilog [list node.v cayley_sum.v tb_cayley_sum.v]
synth_design -top cayley_sum -part xc7a12ti-csg325-1L
report_utilization
```

> **Tcl path tips.** Use forward slashes or `{braces}` for Windows paths (double quotes
> treat `\` as an escape). Wrap multiple file names in `[list ...]` so `read_verilog` /
> `add_files` don't split a path containing spaces.

---

## Verification

The RTL is checked against `model_uni.py` on six vectors:

| `i1 i2 i3` | `l1..l6` | Expected sum |
|------------|----------|:------------:|
| 3 3 3 | 3 3 3 3 3 3 | 27 |
| 1 2 3 | 4 5 6 7 8 9 | 45 |
| 0 0 0 | 0 0 0 0 0 0 | 0 |
| 31 31 31 | 31×6 | 279 |
| 1 0 0 | 0 0 0 0 0 0 | 1 |
| 10 20 5 | 7 0 31 1 2 30 | 106 |

All pass in both the oracle and the Verilog testbench.

---

## FPGA utilization (xc7a12ti reference)

| Resource | Count | Note |
|----------|:-----:|------|
| **LUT** | 32 | combinational compute gates after optimization |
| **FF** | 87 | every register bit; leaf carry flags are pruned (constant 0) |
| **IO** | 60 | `clk`+`rst` + 9×5 operand bits + 12 result bits + `root_active` |
| **BUFG** | 1 | single clock buffer |

Timing is clean (no failing endpoints). These numbers are small by design — the whole
tree reuses one minimal cell.

---

## Design principles

- **One cell everywhere** — no bespoke leaf/root variants, only tie-offs + parameters.
- **No logic outside the nodes** — the result lives in the root's own shift register.
- **Minimal state** — 5-bit operand memory, four one-bit flags, two carry bits. No clock
  counter, no extra "data-valid" flag.
