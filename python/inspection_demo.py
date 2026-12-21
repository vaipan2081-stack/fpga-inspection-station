"""
inspection_demo.py - the "factory inspection station" built on the FPGA
pipeline.  Runs on the laptop with the SAME integer maths as the hardware
(golden.py), so the verdicts match what the board decides.

What it does
  1. CALIBRATE  learn the golden window (min/max strong-edge count) from
                known-good boards, separately for Sobel X and Sobel Y.
  2. EVALUATE   run held-out good boards and every defect type through the
                window and report the false-reject and detection rates.
  3. FIGURE     docs/img/inspection_results.png
  4. EXPORT     (--export) the window as Verilog generics, and test vectors
                for tb/tb_inspect.v so the RTL can be checked against this model.

    python3 python/inspection_demo.py                # calibrate + evaluate + figure
    python3 python/inspection_demo.py --k 2          # tighter window (catches more, risks false rejects)
    python3 python/inspection_demo.py --export       # also write sim/vectors/pcb_* for tb_inspect

The decision rule is exactly control_fsm.v:
        count < MIN            -> FAIL (too few edges: something is missing)
        count > MAX            -> FAIL (too many edges: scratch, bridge, debris)
        MIN <= count <= MAX    -> PASS
A board is rejected if EITHER the Sobel-X run or the Sobel-Y run fails.
"""
import argparse
import os

import numpy as np

import golden as g
from make_pcb_images import DEFECTS, draw_pcb

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
EDGE_THR = 128                      # same as .edge_thr(8'd128) in top.v
N_TRAIN, N_TEST, N_DEFECT = 30, 30, 20


def edge_counts(rgb):
    """(Sobel-X count, Sobel-Y count) exactly as proc_pipeline / edge_density produce them."""
    gray = g.rgb2gray(rgb)
    return (g.edge_count(g.conv(gray, 0), EDGE_THR),
            g.edge_count(g.conv(gray, 1), EDGE_THR))


def verdict(count, lo, hi):
    """Same rule as control_fsm.v.  Returns (alert, reason): reason 0 pass, 1 too few, 2 too many."""
    if count < lo:
        return 1, 1
    if count > hi:
        return 1, 2
    return 0, 0


def calibrate(train_counts, k):
    """Window = mean +- k standard deviations of the known-good boards."""
    mean, sd = train_counts.mean(axis=0), train_counts.std(axis=0, ddof=1)
    lo = np.floor(mean - k * sd).astype(int)
    hi = np.ceil(mean + k * sd).astype(int)
    return lo, hi, mean, sd


def board_fails(cx, cy, lo, hi):
    """Returns (fail_x, fail_y, fail_either)."""
    fx = verdict(cx, lo[0], hi[0])[0]
    fy = verdict(cy, lo[1], hi[1])[0]
    return fx, fy, int(fx or fy)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--k", type=float, default=3.0, help="window half-width in standard deviations (default 3)")
    ap.add_argument("--export", action="store_true", help="write RTL test vectors to sim/vectors/")
    ap.add_argument("--no-figure", action="store_true")
    args = ap.parse_args()

    # separate random streams so training, test and defect boards are all different
    train = np.array([edge_counts(draw_pcb(np.random.default_rng(1000 + i))) for i in range(N_TRAIN)])
    test = np.array([edge_counts(draw_pcb(np.random.default_rng(2000 + i))) for i in range(N_TEST)])
    bad = {d: np.array([edge_counts(draw_pcb(np.random.default_rng(3000 + 100 * j + i), d))
                        for i in range(N_DEFECT)]) for j, d in enumerate(DEFECTS)}

    lo, hi, mean, sd = calibrate(train, args.k)
    print(f"\nCALIBRATION  ({N_TRAIN} known-good boards, window = mean +- {args.k:g} sigma)")
    print(f"  Sobel X: mean {mean[0]:.0f}  sigma {sd[0]:.1f}   window {lo[0]} .. {hi[0]}")
    print(f"  Sobel Y: mean {mean[1]:.0f}  sigma {sd[1]:.1f}   window {lo[1]} .. {hi[1]}")

    # ---------------- evaluate ----------------
    fr = np.array([board_fails(cx, cy, lo, hi) for cx, cy in test])
    print(f"\nEVALUATION  (rejected boards out of {N_TEST} held-out good / {N_DEFECT} per defect)")
    print(f"  {'':18s} {'X only':>8s} {'Y only':>8s} {'X or Y':>8s}")
    print(f"  {'good (false reject)':18s} {fr[:, 0].sum():8d} {fr[:, 1].sum():8d} {fr[:, 2].sum():8d}")
    rates = {}
    for d in DEFECTS:
        f = np.array([board_fails(cx, cy, lo, hi) for cx, cy in bad[d]])
        rates[d] = f.mean(axis=0)
        print(f"  {d:18s} {f[:, 0].sum():8d} {f[:, 1].sum():8d} {f[:, 2].sum():8d}")
    print("\nDETECTION RATE (X or Y): " + ", ".join(f"{d} {100 * rates[d][2]:.0f}%" for d in DEFECTS))
    print(f"FALSE-REJECT RATE (X or Y): {100 * fr[:, 2].mean():.1f}%")

    print("\nFOR THE FPGA (Vivado generics / top.v parameters):")
    print(f"  -generic DENSITY_MIN={lo[0]} -generic DENSITY_LIMIT={hi[0]} "
          f"-generic DENSITY_MIN_Y={lo[1]} -generic DENSITY_LIMIT_Y={hi[1]}")

    if not args.no_figure:
        figure(train, test, bad, lo, hi, args.k)
    if args.export:
        export(lo, hi)


# ---------------------------------------------------------------------------
def figure(train, test, bad, lo, hi, k):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Rectangle

    fig = plt.figure(figsize=(13, 8.2))
    gs = fig.add_gridspec(2, 7, height_ratios=[1, 1.9], hspace=0.18, wspace=0.08)

    rng = np.random.default_rng(7)
    shots = [("good", None)] + [(d, d) for d in DEFECTS]
    for i, (name, d) in enumerate(shots):
        rgb = draw_pcb(rng, d)
        cx, cy = edge_counts(rgb)
        fail = board_fails(cx, cy, lo, hi)[2]
        ax = fig.add_subplot(gs[0, i])
        ax.imshow(rgb)
        ax.set_xticks([]); ax.set_yticks([])
        ax.set_title(name.replace("_", " "), fontsize=9)
        ax.set_xlabel("FAIL" if fail else "PASS", fontsize=9, fontweight="bold",
                      color="#c0392b" if fail else "#1e8449")

    ax = fig.add_subplot(gs[1, :])
    ax.add_patch(Rectangle((lo[0], lo[1]), hi[0] - lo[0], hi[1] - lo[1], fill=True,
                           facecolor="#d5f5e3", edgecolor="#1e8449", lw=1.5, label="PASS window"))
    ax.scatter(*test.T, s=22, c="#1e8449", label="good boards (held-out)", zorder=3)
    colours = ["#c0392b", "#e67e22", "#8e44ad", "#2471a3", "#7f8c8d", "#000000"]
    for (d, c), col in zip(bad.items(), colours):
        if d == "no_board":
            continue                                  # (0, 0) is far off-scale; noted below
        ax.scatter(*c.T, s=22, marker="x", c=col, label=d.replace("_", " "), zorder=3)
    ax.set_xlabel("strong-edge pixels after Sobel X")
    ax.set_ylabel("strong-edge pixels after Sobel Y")
    ax.set_title(f"Edge-count window learned from {len(train)} good boards (mean +- {k:g} sigma). "
                 "Outside the box = FAIL.", fontsize=10)
    shown = [test] + [c for d, c in bad.items() if d != "no_board"]
    allx = np.concatenate([c[:, 0] for c in shown] + [[lo[0], hi[0]]])
    ally = np.concatenate([c[:, 1] for c in shown] + [[lo[1], hi[1]]])
    ax.set_xlim(allx.min() - 150, allx.max() + 150)    # zoom on the interesting region
    ax.set_ylim(ally.min() - 200, ally.max() + 200)
    ax.text(0.01, 0.97, "no board / empty slot: both counts = 0 (far off-scale to the lower left) -> FAIL, too few edges",
            transform=ax.transAxes, fontsize=8, va="top", color="#000000")
    ax.legend(fontsize=8, ncol=3, loc="lower right")
    ax.grid(alpha=0.25)

    out = os.path.join(ROOT, "docs", "img", "inspection_results.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    fig.savefig(out, dpi=130, bbox_inches="tight")
    print(f"\nwrote {os.path.relpath(out, ROOT)}")


# ---------------------------------------------------------------------------
def export(lo, hi):
    """Write test vectors for tb/tb_inspect.v.  The expected verdicts come from this
    Python model; the testbench checks that the RTL reaches the same ones."""
    vec = os.path.join(ROOT, "sim", "vectors")
    os.makedirs(vec, exist_ok=True)
    cases = [("good", None, 2100 + i) for i in range(4)]
    for j, d in enumerate(DEFECTS):
        cases += [(d, d, 4000 + 100 * j + i) for i in range(2)]

    lines = []
    for n, (name, d, seed) in enumerate(cases):
        rgb = draw_pcb(np.random.default_rng(seed), d)
        gray = g.rgb2gray(rgb)
        g.write_hex(f"{vec}/pcb_{n}.hex", gray)
        cx, cy = edge_counts(rgb)
        ax_, rx = verdict(cx, lo[0], hi[0])
        ay_, ry = verdict(cy, lo[1], hi[1])
        lines.append(f"{cx:05x} {cy:05x} {ax_:x} {rx:x} {ay_:x} {ry:x}")
        print(f"  pcb_{n:<2d} {name:17s} X {cx:5d} -> {'FAIL' if ax_ else 'pass'}/{rx}   "
              f"Y {cy:5d} -> {'FAIL' if ay_ else 'pass'}/{ry}")
    with open(f"{vec}/pcb_manifest.hex", "w") as f:
        f.write("\n".join(lines) + "\n")
    with open(f"{vec}/pcb_window.vh", "w") as f:
        f.write(f"`define WIN_MIN_X {lo[0]}\n`define WIN_MAX_X {hi[0]}\n"
                f"`define WIN_MIN_Y {lo[1]}\n`define WIN_MAX_Y {hi[1]}\n"
                f"`define PCB_COUNT {len(cases)}\n")
    print(f"wrote {len(cases)} boards + pcb_manifest.hex + pcb_window.vh to sim/vectors/")


if __name__ == "__main__":
    main()
