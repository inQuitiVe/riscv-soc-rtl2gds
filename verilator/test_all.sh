#!/bin/bash
# Licensed under the Apache License, Version 2.0, see LICENSE.md for details.
# SPDX-License-Identifier: Apache-2.0
#
# Compiles the software, builds the SoC with Verilator and runs every program on it.
#   verilator/test_all.sh [--jobs N] [program ...]      e.g. test_muldiv test_uart
# Needs verilator and riscv64-unknown-elf-gcc. Logs stay in verilator/runs/<program>/; no waveforms are recorded.
set -euo pipefail
cd "$(dirname "$0")"
jobs=4
[ "${1:-}" = --jobs ] && { jobs=$2; shift 2; }

make -C ../sw > software.log 2>&1 || { tail -n 20 software.log; exit 1; }
VERILATOR_TRACE= ./run_verilator.sh --build > build.log 2>&1 && [ -x obj_dir/Vtb_croc_soc ] || { tail -n 20 build.log; exit 1; }

here=$PWD
run() {
  local name=$1 hex="$here/../sw/bin/test/$1.hex"
  [ -f "$hex" ] || hex="$here/../sw/bin/$name.hex"
  mkdir -p "$here/runs/$name" && cd "$here/runs/$name"
  # a program that never reaches its end is stopped after five minutes and counts as failed
  perl -e 'alarm 300; exec @ARGV' "$here/obj_dir/Vtb_croc_soc" "+binary=$hex" > log 2>&1 || true
  if grep -q "Simulation finished: SUCCESS" log; then echo "PASS  $name"; else echo "FAIL  $name"; fi
}
export -f run; export here
# test_idma needs the optional DMA engine, which this chip leaves out (iDMAEnable in rtl/croc_pkg.sv).
[ $# -gt 0 ] || set -- helloworld $(cd ../sw/test && ls test_*.c | sed 's/\.c$//' | grep -v test_idma)
printf '%s\n' "$@" | xargs -P "$jobs" -I{} bash -c 'run {}' | sort -k2 | tee results.log
! grep -q FAIL results.log
