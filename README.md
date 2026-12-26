# RISC-V SoC from RTL to GDSII

[![CI](https://github.com/inQuitiVe/riscv-soc-rtl2gds/actions/workflows/ci.yml/badge.svg)](https://github.com/inQuitiVe/riscv-soc-rtl2gds/actions/workflows/ci.yml)

![The chip being built: the cells gather by function below the memory, then the wires appear layer by layer](docs/figures/layout.webp)

*The finished chip, placed and routed from this RTL with OpenROAD in the open IHP 130 nm process.*

**Why it is needed.** A small chip has few choices, but each of them costs silicon: how many pads, how to split the memory, which instructions the core runs in hardware. [Croc](https://github.com/pulp-platform/croc), the open RISC-V chip this project starts from, fixes them all. What each choice costs only shows after the whole chip is synthesized.

**What it does.** This project turns the choices into parameters, synthesizes the chip for each value, and takes the best configuration to a finished layout. All tools are open, from RTL to GDSII.

| Choice | Measured | Taken | What it brings |
|---|---|---|---|
| GPIO pads | 8, 16, 24, 32 | 8 | **22.7% less area** than 32 pads, or 24 more supply pads |
| 4 KiB of memory | 1, 2, 4, 8 banks | 1 × 1024 words | 2.8% less area than 2 banks, 16.4% less than 8 |
| Core extensions | 4 multipliers (M) × 4 sets of bit operations (B) | fast M, no B | **9.6× faster** matrix product than without M, for 3.0% more area |
| Adder and multiplier | generated or left to the tool, with 2 Yosys passes | generated: Han-Carlson adder, Booth-Dadda multiplier | adder proven, multiplier checked for all 2³² inputs |

Area always means the whole synthesized chip, compared with Croc's own configuration: 32 GPIO pads, 2 × 512 words, no M and no B.

## At a glance

| Property | Value |
|---|---|
| Core | CVE2, RV32IM with a multiplier in hardware, 2-stage pipeline |
| Memory | 4 KiB SRAM in one macro |
| Peripherals | UART, 8 GPIOs, timer, interrupt timer (CLINT), JTAG debug |
| Clock | 100 MHz, met with 0.27 ns to spare on the wires extracted from the layout (typical corner) |
| Chip | 1.92 × 1.92 mm with 64 pads |
| Synthesized area | 1,588,178 µm² (Yosys, IHP SG13G2) |
| Routing | 0 design-rule violations (OpenROAD detailed router) |
| Verification | 10 programs on the simulated SoC; adder proven; all 2³² inputs of the 16×16 multiplier checked |

```mermaid
flowchart LR
    jtag["JTAG"] --> dbg["Debug unit"]
    subgraph soc [SoC]
        core["CVE2 core<br/>RV32IM"] --> bus{{"Crossbar<br/>(OBI bus)"}}
        dbg --> bus
        bus --> sram["SRAM<br/>1024 x 32"]
        bus --> per["Peripherals<br/>UART, GPIO, timers"]
        bus --> user["User domain<br/>free for an accelerator"]
    end
    per --> pads["8 GPIO pads, UART"]
```

## How it was built

| Stage | Work | Where |
|---|---|---|
| Starting point | Croc SoC with its flow scripts (see [Credits](#credits)) | first commit |
| Parameters | Pads, memory banks and core extensions as `CUSTOM_*` defines, SRAM wrappers for the new shapes | `rtl/croc_pkg.sv`, `ihp13/tc_sram_impl.sv` |
| Exploration | One script that synthesizes every variant in its own folder, in parallel | `yosys/sweep.py` |
| Arithmetic | Generated adder and multiplier in the core, with a signed wrapper | `rtl/vlsiffra/` |
| Layout | New pad ring, one memory macro, timing on extracted wires, synthesis to GDSII in one command | `openroad/`, `run_flow.sh` |
| Verification | Proof and exhaustive check of the arithmetic, software tests on the SoC | `verify/`, `verilator/test_all.sh` |

## Design exploration

Every value is one synthesis of the whole chip. The three groups change one choice each and keep the others as in Croc.

![Area of the chip for 4 pad counts, 4 memory shapes and 16 sets of core extensions](docs/figures/sweeps.svg)

**Pads cost more than logic.** Eight GPIO pads take about 121,000 µm², almost half the area of the whole CVE2 core (272,000 µm² with its multiplier). The finished chip keeps the 64-pad ring and gives the 24 freed sites to the power supply.

**One large memory beats many small ones.** Every macro repeats the circuits around its cell array. Eight banks of 128 words cost 307,000 µm² more than one bank of 1024.

**The fast multiplier is the point where speed stops being cheap.** An 8 × 8 matrix product takes 85,813 cycles without M, 17,194 with the slow multiplier, 8,922 with the fast one and 7,898 with the single-cycle one. The step from fast to single-cycle saves 11% of the cycles and nearly doubles the area that M adds. The bit operations add another 1.5% to 4.1%, which only code that uses them earns back, so the chip leaves them out.

**The synthesis tool can beat a hand-picked circuit.** The Yosys pass `alumacc` adds the partial products and the accumulator in one tree, without a finished product in between. Compared with `booth`, the pass Croc uses, that gains 0.65 ns on the slowest path of the core before placement, for 1% more core area. No generated unit gains as much. [docs/arithmetic.md](docs/arithmetic.md) has the full comparison.

## Design

**Signed multiplication from an unsigned unit.** The generator makes unsigned 16×16 multipliers, and the core needs signed 17×17. With sign bits $s_a$, $s_b$ and the low 16 bits $a$, $b$:

$$
(a - 2^{16}s_a)(b - 2^{16}s_b) = ab - 2^{16}(s_a b + s_b a) + 2^{32} s_a s_b
$$

The wrapper adds the last three terms to the unsigned product. The core uses this one 17×17 unit for all four multiply instructions: 3 cycles for the low half of a product, 4 for the high half.

**One source for all variants.** `rtl/croc_pkg.sv` holds the defaults, which describe the finished chip. A sweep overrides them with `+define+CUSTOM_…`, and pads, address map and memory wrappers follow.

## Verification

| What | How | Result | Command |
|---|---|---|---|
| 34-bit adder | Formal proof against `a + b` (Yosys) | proven for every input | `verify/run.sh` |
| Unsigned 16×16 multiplier | Every input pair | 2³² of 2³² correct | `verify/run.sh` |
| Signed 17×17 multiplier | Corner values and random pairs | 2,065,536 of 2,065,536 correct | `verify/run.sh` |
| Whole SoC | 10 programs loaded over JTAG, among them all RV32M instructions, UART, GPIO, timers and interrupts | 10 of 10 pass | `verilator/test_all.sh` |

## Results

The finished layout, from `run_flow.sh`:

| Result | Value | Tool |
|---|---|---|
| Setup slack at 100 MHz | +0.27 ns (typical corner) | OpenROAD, extracted wires |
| Hold slack | +0.07 ns (fast corner) | OpenROAD, extracted wires |
| Design-rule violations after routing | 0 | OpenROAD |
| Placed cells | 37,215 and one SRAM macro | OpenROAD |
| Signal wiring | 1.75 m | OpenROAD |
| Power at 100 MHz | 38 mW, estimated with default switching activity | OpenROAD |

**Timing closes only when the flow sees the real wires.** The technology file gives a Metal 3 wire 0.092 fF/µm, and the values the PDK fits to extracted layouts give 0.183 fF/µm. With the first number the flow reported +0.02 ns, and the extracted layout then missed 100 MHz by 2.07 ns. The flow now plans with the fitted values, keeps a margin before routing, and checks the result on extracted wires. All of it is in `openroad/scripts/`.

[docs/results/](docs/results) holds the numbers of every sweep and of the finished chip.

## Run it

The checks need Verilator 5.042 or newer, Yosys and `riscv64-unknown-elf-gcc`:

```bash
verilator/test_all.sh          # software on the whole SoC, about 5 minutes
verify/run.sh                  # adder proof and multiplier checks
```

The flow runs in the tool container of the Croc project, which holds all tools and the process data:

```bash
docker run --rm -it -v "$PWD":/croc -w /croc --entrypoint bash hpretl/iic-osic-tools:2025.12 -l
./run_flow.sh                  # synthesis, place and route, timing, GDS: about 1.5 hours
python3 yosys/sweep.py gpio    # one sweep: gpio, sram, core or arith
```

```text
rtl/          SoC, core and peripherals; vlsiffra/ holds the generated arithmetic
verify/       proof and exhaustive checks of the arithmetic
verilator/    simulation of the whole SoC
sw/           test programs and drivers
yosys/        synthesis and sweeps
openroad/     floorplan, placement, clock tree, routing
klayout/      GDS and seal ring; metal fill as an extra step
docs/         arithmetic study, results, figures, the Croc manual
```

## Credits

- [Croc](https://github.com/pulp-platform/croc) by ETH Zurich and the University of Bologna: the SoC, its peripherals and the flow scripts, imported at `a72ac31`. [Its manual](docs/croc/README.md) covers the memory map and the tool setup.
- [CVE2](https://github.com/openhwgroup/cve2) core by the OpenHW Group, and the [VLSIFFRA](https://github.com/antonblanchard/vlsiffra) arithmetic generator.
- Project by Chi-Han Chiu and Yuan Lin Huang, ECE 260C, UC San Diego, Spring 2026. [Report](https://inquitive.github.io/assets/docs/croc-riscv-report.pdf).

Released under the Solderpad Hardware License v0.51, like Croc.
