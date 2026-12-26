#!/bin/bash
# Checks the arithmetic units on their own, all three at the same time.
# Needs yosys, verilator, python3 and a C compiler.   Usage: verify/run.sh [--jobs N]
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT

adder() {
  yosys -Q verify/add34u.ys > "$build/adder.log" && grep -E "Of those cells|proven!" "$build/adder.log"
}
kernel() {
  python3 verify/mult16u.py "$@"
}
signed() {
  verilator --binary --timing -Wno-fatal --Mdir "$build/tb" --top-module tb_mult17_signed \
    verify/tb_mult17_signed.sv rtl/vlsiffra/cve2_mult17_signed.sv rtl/vlsiffra/vlsiffra_mult16u.v > "$build/build.log" 2>&1 \
    || { cat "$build/build.log"; return 1; }
  "$build/tb/Vtb_mult17_signed" > "$build/tb.log" && grep "input pairs" "$build/tb.log"
}

adder       > "$build/1" 2>&1 & p1=$!
kernel "$@" > "$build/2" 2>&1 & p2=$!
signed      > "$build/3" 2>&1 & p3=$!
code=0
report() { # name, process, output file
  wait "$2" && verdict=PASS || { verdict=FAIL; code=1; }
  echo "$verdict  $1"; sed 's/^/      /' "$3"
}
report "34-bit adder equals a + b (proof)" $p1 "$build/1"
report "unsigned 16x16 multiplier, every input pair" $p2 "$build/2"
report "signed 17x17 multiplier, corner values and random pairs" $p3 "$build/3"
exit $code
