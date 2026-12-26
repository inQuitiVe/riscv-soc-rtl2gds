# Draws docs/figures/sweeps.svg from the three chip sweeps in docs/results/.
#   python3 docs/figures/sweeps.py          needs matplotlib
import csv
from pathlib import Path

import matplotlib
matplotlib.use("svg")
import matplotlib.colors
import matplotlib.pyplot as plt
import matplotlib.ticker

HERE = Path(__file__).resolve().parent
RESULTS = HERE.parent / "results"
INK, DIM, GRID, BAR, BEST = "#1f2328", "#59636e", "#d8dee4", "#9db7dd", "#1f5fbf"
plt.rcParams.update({"font.family": "sans-serif", "font.sans-serif": ["Helvetica Neue", "Arial", "DejaVu Sans"],
                     "font.size": 11, "text.color": INK, "axes.labelcolor": DIM, "xtick.color": INK, "ytick.color": INK,
                     "svg.fonttype": "path", "svg.hashsalt": "sweeps"})


def rows(name):
    with open(RESULTS / f"{name}.csv") as f:
        return list(csv.DictReader(f))


def area(row):
    return float(row["area_um2"]) / 1e6


def panel(ax, title, labels, values, chosen):
    y = range(len(values))
    ax.barh(y, values, height=0.68, color=[BEST if i == chosen else BAR for i in y])
    for i, v in zip(y, values):
        ax.text(v + 0.02, i, f"{v:.2f}", va="center", color=INK, fontweight="bold" if i == chosen else "normal",
                bbox=dict(facecolor="white", edgecolor="none", pad=1.5))
    ax.set_yticks(list(y), labels)
    ax.invert_yaxis()
    ax.set_title(title, loc="left", fontsize=12.5, fontweight="bold", pad=8)
    ax.set_xlim(0, 2.1)
    ax.xaxis.set_major_locator(matplotlib.ticker.MultipleLocator(0.5))
    ax.grid(axis="x", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.tick_params(length=0)
    for s in ax.spines.values():
        s.set_visible(False)


gpio, sram, core = rows("gpio"), rows("sram"), rows("core")
gpio.sort(key=lambda r: int(r["GPIO_COUNT"]))
sram.sort(key=lambda r: int(r["SRAM_BANKS"]))
M = ["none", "slow", "fast", "single-cycle"]
B = ["none", "balanced", "OTEarlGrey", "full"]
extra = {(int(r["RV32M"]), int(r["RV32B"])): float(r["area_um2"]) for r in core}
base = extra[0, 0]

fig = plt.figure(figsize=(10.4, 5.2))
grid = fig.add_gridspec(2, 2, width_ratios=[1, 1.12], wspace=0.36, hspace=0.55, left=0.118, right=0.99, top=0.9, bottom=0.115)
top, low, right = fig.add_subplot(grid[0, 0]), fig.add_subplot(grid[1, 0]), fig.add_subplot(grid[:, 1])
panel(top, "GPIO pads", [f"{r['GPIO_COUNT']} pads" for r in gpio], [area(r) for r in gpio], 0)
panel(low, "4 KiB of memory", [f"{r['SRAM_BANKS']} × {r['SRAM_DEPTH']} words" for r in sram], [area(r) for r in sram], 0)
low.set_xlabel("Area of the synthesized chip (mm²)")

# Core extensions: what each set adds to the chip with the plain core.
cmap = matplotlib.colors.LinearSegmentedColormap.from_list("blue", ["#eef4fc", "#7ea6de"])
more = [[(extra[m, b] - base) / 1e3 for b in range(4)] for m in range(4)]
right.imshow(more, cmap=cmap, aspect="auto")
for m in range(4):
    for b in range(4):
        right.text(b, m, "0" if m == b == 0 else f"{more[m][b]:+.0f}", ha="center", va="center", fontsize=13,
                   fontweight="bold" if (m, b) == (2, 0) else "normal")
for k in (0.5, 1.5, 2.5):
    right.axhline(k, color="white", linewidth=3)
    right.axvline(k, color="white", linewidth=3)
right.add_patch(plt.Rectangle((-0.47, 1.53), 0.94, 0.94, fill=False, edgecolor=BEST, linewidth=2.5))
right.set_xticks(range(4), B)
right.set_yticks(range(4), M)
right.set_xlabel("Bit operations (B)")
right.set_ylabel("Multiply and divide (M)")
right.set_title("Core extensions: added area (1000 µm²)", loc="left", fontsize=12.5, fontweight="bold", pad=8)
right.tick_params(length=0)
for s in right.spines.values():
    s.set_visible(False)

fig.savefig(HERE / "sweeps.svg", metadata={"Date": None})
print("wrote", HERE / "sweeps.svg")
