#!/usr/bin/env python3
"""Checks the generated 16x16 multiplier against a * b for all 2^32 input pairs.

    python3 verify/mult16u.py [--jobs N]     (from the repository root; needs yosys and a C compiler)

Yosys turns the netlist into two-input gates. Each gate becomes one bitwise operation on
256-bit words, so one pass through the circuit evaluates 256 input pairs.
"""
import argparse
import json
import os
import subprocess
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GATES = {"$_AND_": "{A} & {B}", "$_OR_": "{A} | {B}", "$_XOR_": "{A} ^ {B}", "$_XNOR_": "~({A} ^ {B})",
         "$_NAND_": "~({A} & {B})", "$_NOR_": "~({A} | {B})", "$_ANDNOT_": "{A} & ~{B}", "$_ORNOT_": "{A} | ~{B}",
         "$_NOT_": "~{A}", "$_MUX_": "({A} & ~{S}) | ({B} & {S})"}

MAIN = """
int main(int argc, char **argv) {
  int from = atoi(argv[1]), to = atoi(argv[2]); (void)argc;
  /* bit k of lane number i, for the low 8 bits of a */
  V lane[8]; for (int k = 0; k < 8; k++) for (int w = 0; w < 4; w++) { lane[k][w] = 0;
    for (int i = 0; i < 64; i++) lane[k][w] |= (uint64_t)(((w * 64 + i) >> k) & 1) << i; }
  unsigned long long pairs = 0, wrong = 0;
  for (int b = from; b < to; b++) for (int hi = 0; hi < 256; hi++) {
    V a_[16], b_[16], o_[32];
    for (int k = 0; k < 8; k++) { a_[k] = lane[k]; a_[k + 8] = (V){} - (V){(hi >> k) & 1, (hi >> k) & 1, (hi >> k) & 1, (hi >> k) & 1}; }
    for (int k = 0; k < 16; k++) b_[k] = (V){} - (V){(b >> k) & 1, (b >> k) & 1, (b >> k) & 1, (b >> k) & 1};
    circuit(a_, b_, o_);
    /* a * b = sum over the bits of a of (b << k), added bit by bit */
    V s[32] = {};
    for (int k = 0; k < 16; k++) { V c = {}; for (int j = k; j < 32; j++) {
      V x = j - k < 16 ? a_[k] & b_[j - k] : (V){}; V t = s[j] ^ x; V n = (s[j] & x) | (c & t); s[j] = t ^ c; c = n; } }
    V bad = {}; for (int j = 0; j < 32; j++) bad |= s[j] ^ o_[j];
    for (int w = 0; w < 4; w++) wrong += __builtin_popcountll(bad[w]);
    pairs += 256;
  }
  printf("%llu %llu\\n", pairs, wrong);
  return 0;
}
"""


def circuit(netlist):
    mod = json.loads(netlist.read_text())["modules"]["vlsiffra_mult16u"]
    name = {"0": "(V){}", "1": "~(V){}"}
    for port in "ab":
        name.update({bit: f"{port}[{i}]" for i, bit in enumerate(mod["ports"][port]["bits"])})
    body, waiting = [], list(mod["cells"].values())
    while waiting:
        later = []
        for c in waiting:
            pins = {p: bits[0] for p, bits in c["connections"].items()}
            out = pins.pop("Y")
            if all(p in name for p in pins.values()):
                body.append(f"  V n{out} = {GATES[c['type']].format(**{k: name[v] for k, v in pins.items()})};")
                name[out] = f"n{out}"
            else:
                later.append(c)
        assert len(later) < len(waiting), "the netlist has a loop"
        waiting = later
    body += [f"  o[{i}] = {name[bit]};" for i, bit in enumerate(mod["ports"]["o"]["bits"])]
    return "static void circuit(const V *a, const V *b, V *o) {\n" + "\n".join(body) + "\n}\n", len(mod["cells"])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    jobs = ap.parse_args().jobs
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        subprocess.run(["yosys", "-Q", "-q", "-p", f"read_verilog {ROOT}/rtl/vlsiffra/vlsiffra_mult16u.v; "
                        "flatten; proc; opt; techmap; opt; abc -g AND,OR,XOR,NAND,NOR,XNOR,ANDNOT,ORNOT,MUX; "
                        f"opt_clean -purge; write_json {tmp}/m.json"], check=True)
        text, gates = circuit(tmp / "m.json")
        (tmp / "m.c").write_text("#include <stdint.h>\n#include <stdio.h>\n#include <stdlib.h>\n"
                                 "typedef uint64_t V __attribute__((vector_size(32)));\n" + text + MAIN)
        subprocess.run(["cc", "-O2", "-o", tmp / "m", tmp / "m.c"], check=True)
        print(f"vlsiffra_mult16u: {gates} gates", flush=True)
        start = time.time()
        step = 1024
        with ThreadPoolExecutor(jobs) as pool:
            parts = pool.map(lambda b: subprocess.run([tmp / "m", str(b), str(b + step)], check=True, capture_output=True,
                                                      text=True).stdout.split(), range(0, 1 << 16, step))
            pairs, wrong = (sum(map(int, column)) for column in zip(*parts))
        print(f"{pairs:,} input pairs, {wrong:,} wrong ({time.time() - start:.0f} s)")
        raise SystemExit(wrong != 0 or pairs != 1 << 32)


if __name__ == "__main__":
    main()
