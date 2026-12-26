# Generated arithmetic against the synthesis tool

The slowest path of the CVE2 core runs through its multiplier and its adder. Two ways to make it faster are to replace these units with generated circuits, or to let the synthesis tool map them differently. This study measures both.

**Setup.** `core_wrap` in IHP SG13G2, typical corner, synthesized with Yosys and ABC for a 10 ns clock. *Slack* is what OpenSTA leaves of the 10 ns on the slowest register-to-register path, before placement. Repeated runs differ by up to 0.3% in area and 0.15 ns in slack.

## The units

| Unit | Structure | Where |
|---|---|---|
| 34-bit adder | Han-Carlson prefix adder from the VLSIFFRA generator | `rtl/vlsiffra/vlsiffra_add34u.v` |
| 16×16 multiplier | Booth encoding and a Dadda tree, from the same generator | `rtl/vlsiffra/vlsiffra_mult16u.v` |
| 17×17 signed multiplier | The unsigned multiplier with a sign correction around it | `rtl/vlsiffra/cve2_mult17_signed.sv` |

The core multiplies signed 17-bit numbers, and the generator only makes unsigned 16-bit multipliers. With $A = a - 2^{16}s_a$ and $B = b - 2^{16}s_b$, where $s_a$ and $s_b$ are the sign bits:

$$
AB = ab - 2^{16}(s_a b + s_b a) + 2^{32} s_a s_b
$$

## Generated units or a synthesis option

`booth` and `alumacc` are two Yosys passes that map arithmetic. Croc uses `booth`.

| Yosys pass | Adder | Multiplier | Area (µm²) | Slack (ns) |
|---|---|---|---|---|
| `booth` | from the tool | from the tool | **270,557** | 3.87 |
| `booth` | from the tool | generated | 270,743 | 2.89 |
| `booth` | generated | from the tool | 272,103 | 3.94 |
| `booth` | generated | generated | 271,633 | 3.19 |
| `alumacc` | from the tool | from the tool | 273,305 | **4.52** |
| `alumacc` | from the tool | generated | 272,158 | 2.66 |
| `alumacc` | generated | from the tool | 276,159 | 4.30 |
| `alumacc` | generated | generated | 272,172 | 2.90 |

`python3 yosys/sweep.py arith` repeats this table, and [`results/arith.csv`](results/arith.csv) holds it.

**One synthesis option beats every generated unit.** `alumacc` gains 0.65 ns for 1% more area. It merges the multiplication and the following addition into one carry-save tree, which a separate multiplier block prevents.

**The sign correction costs the multiplier its lead.** It sits behind the generated multiplier in the same cycle and takes about 1 ns with `booth`.

## Which adder and which multiplier

An earlier batch compared the generator's algorithms, with `booth` and the generated multiplier:

| Adder | Area (µm²) | Slack (ns) |
|---|---|---|
| Kogge-Stone | 272,714 | 3.09 |
| Brent-Kung | 273,039 | 3.28 |
| **Han-Carlson** | **270,564** | 3.20 |

Han-Carlson has the smallest area and is within the run-to-run spread of the fastest. With it, the final adder inside the multiplier and the form of the sign correction were varied:

| Final adder in the multiplier | Correction | Area (µm²) | Slack (ns) |
|---|---|---|---|
| **Brent-Kung** | **plain subtraction** | 270,564 | **3.20** |
| Brent-Kung | carry-save | 272,943 | 2.71 |
| Kogge-Stone | plain subtraction | 270,446 | 2.84 |
| Kogge-Stone | carry-save | **270,100** | 2.78 |
| Han-Carlson | plain subtraction | 271,693 | 2.95 |
| Han-Carlson | carry-save | 273,563 | 3.03 |

**Plain RTL gives the tool more freedom.** The hand-made carry-save correction is slower in two of three cases, because ABC may restructure a subtraction but not a fixed tree.

## Checks

`verify/run.sh` proves the units correct:

| Unit | Check |
|---|---|
| Adder | Formal proof against `a + b`, all 34 output bits |
| Unsigned multiplier | All 2³² operand pairs |
| Signed multiplier | 2,065,536 pairs: all sign cases, carry boundaries and random values |
