#!/usr/bin/env python3
# Licensed under the Apache License, Version 2.0, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0
"""Synthesize the chip over a range of configurations and record area and cell count.

    python3 yosys/sweep.py gpio sram core arith   # which sweeps to run; no name runs all of them
    python3 yosys/sweep.py gpio --jobs 4          # synthesis runs at the same time, about 1 GB each

gpio, sram and core synthesize the whole chip. Each changes one or two knobs and keeps the
others at BASELINE. arith synthesizes the core of the final chip with and without the
generated adder and multiplier, and also reports the worst setup slack at 10 ns. A knob is a
`+define+CUSTOM_*` line in front of the Bender file list; rtl/croc_pkg.sv holds the
defaults, which are the chip that goes to layout. Reports of every point stay in
yosys/sweep_runs/, the summary goes to yosys/sweeps/<sweep>.csv.
"""
import argparse
import csv
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

YOSYS = Path(__file__).resolve().parent
RUNS = YOSYS / "sweep_runs"
IMAGE_PDK = Path("/foss/pdks/ihp-sg13g2")
REPO_PDK = YOSYS.parent / "ihp13" / "pdk" / "ihp-sg13g2"

# The configuration of the Croc release this chip starts from.
BASELINE = {
    "GPIO_COUNT": 32,
    "SRAM_BANKS": 2,
    "SRAM_DEPTH": 512,
    "RV32M": 0,
    "RV32B": 0,
    "NO_EXTRA_SUPPLY_PADS": 1,
}

# Values are the enum encodings of rtl/cve2/cve2_pkg.sv.
RV32M = {"none": 0, "slow": 1, "fast": 2, "single_cycle": 3}
RV32B = {"none": 0, "balanced": 1, "otearlgrey": 2, "full": 3}

SRAM_WORDS = 1024
SWEEPS = {
    "gpio": {f"gpio{n}": {"GPIO_COUNT": n} for n in (8, 16, 24, 32)},
    "sram": {f"banks{b}_depth{SRAM_WORDS // b}": {"SRAM_BANKS": b, "SRAM_DEPTH": SRAM_WORDS // b} for b in (1, 2, 4, 8)},
    "core": {f"m_{m}_b_{b}": {"RV32M": mv, "RV32B": bv} for m, mv in RV32M.items() for b, bv in RV32B.items()},
}


# Generated or inferred arithmetic, under both ways Yosys can map + and *.
ARITH = {f"{p}_{a}_adder_{m}_multiplier": {"ARITH_PASS": p, "adder": a, "multiplier": m}
         for p in ("booth", "alumacc") for a in ("inferred", "generated") for m in ("inferred", "generated")}
SWEEPS["arith"] = ARITH

STA = """
read_liberty {lib}
read_verilog {netlist}
link_design core_wrap
create_clock -name clk -period 10 [get_ports clk_i]
report_worst_slack -max
exit
"""


def link_pdk():
    """Use the PDK of the tool container when the repository has none."""
    if not REPO_PDK.exists() and IMAGE_PDK.exists():
        REPO_PDK.parent.mkdir(parents=True, exist_ok=True)
        REPO_PDK.symlink_to(IMAGE_PDK)


def synthesize(sweep, name, knobs):
    project = f"{sweep}_{name}"
    env = {**os.environ, "PROJ_NAME": project}
    if sweep == "arith":
        env.update(TOP_DESIGN="core_wrap", ARITH_PASS=knobs["ARITH_PASS"])
        defines = {f"INFERRED_{unit.upper()}": 1 for unit in ("adder", "multiplier") if knobs[unit] == "inferred"}
    else:
        defines = {**BASELINE, **knobs}

    RUNS.mkdir(exist_ok=True)
    flist = RUNS / f"{project}.flist"
    flist.write_text("".join(f"+define+CUSTOM_{k}={v}\n" for k, v in defines.items())
                     + (YOSYS / "src" / "croc.flist").read_text())
    env["SV_FLIST"] = str(flist.relative_to(YOSYS))

    report = YOSYS / "reports" / f"{project}_area.rpt"
    report.unlink(missing_ok=True)
    with open(RUNS / f"{project}.out", "w") as out:
        code = subprocess.run(["./run_synthesis.sh", "--synth"], cwd=YOSYS, env=env, stdout=out, stderr=out).returncode
    if code or not report.exists():
        raise RuntimeError(f"{project}: synthesis failed ({code}), see {RUNS / project}.out")

    # The last block of the report counts the whole design, submodules included.
    text = report.read_text().split("Count including submodules.")[-1]
    cells = re.search(r"^\s*(\d+)\s+\S+\s+cells\s*$", text, re.M)
    area = re.search(r"Chip area for top module.*?:\s*([\d.]+)", text)
    row = {"name": name, **knobs, "cells": int(cells[1]), "area_um2": round(float(area[1]))}
    if sweep == "arith":
        row["slack_ns"] = worst_slack(project)
    print(project, *(f"{k}={row[k]}" for k in ("area_um2", "cells", "slack_ns") if k in row), flush=True)
    return row


def worst_slack(project):
    """Worst register-to-register setup slack of the core, before layout (OpenSTA)."""
    script = RUNS / f"{project}.sta"
    lib = REPO_PDK / "libs.ref/sg13g2_stdcell/lib/sg13g2_stdcell_typ_1p20V_25C.lib"
    script.write_text(STA.format(lib=lib, netlist=YOSYS / "out" / f"{project}_yosys.v"))
    out = subprocess.run(["sta", "-no_splash", "-no_init", str(script)], capture_output=True, text=True, check=True).stdout
    return float(re.search(r"worst slack\D*?(-?[\d.]+)", out)[1])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("sweeps", nargs="*", metavar="sweep", help=", ".join(SWEEPS))
    ap.add_argument("--jobs", type=int, default=2)
    args = ap.parse_args()
    if unknown := set(args.sweeps) - set(SWEEPS):
        ap.error(f"unknown sweep: {', '.join(sorted(unknown))}")

    link_pdk()
    with ThreadPoolExecutor(args.jobs) as pool:
        wanted = {s: [pool.submit(synthesize, s, n, k) for n, k in SWEEPS[s].items()] for s in args.sweeps or SWEEPS}
        for sweep, points in wanted.items():
            rows = [p.result() for p in points]
            out = YOSYS / "sweeps" / f"{sweep}.csv"
            out.parent.mkdir(exist_ok=True)
            with open(out, "w", newline="") as f:
                w = csv.DictWriter(f, rows[0].keys(), lineterminator="\n")
                w.writeheader()
                w.writerows(rows)


if __name__ == "__main__":
    sys.exit(main())
