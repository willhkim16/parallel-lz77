#!/usr/bin/env python3
"""Draw the speedup plot from the table scripts/collect.py writes, and print the numbers behind it.

    scripts/plot.py results/times.csv --input cit-10mb.txt                 speedup against the baseline
    scripts/plot.py results/times.csv --input cit-10mb.txt --self          self-speedup
    scripts/plot.py ... -o plot.png        (.png, .svg or .pdf; default results/speedup-<input>.png)

Against the baseline (default): each curve is the baseline's median time divided by the parallel
factorizer's median time at P processors. The baseline is `-impl fast` on one processor. The
total always has a curve; a stage has one only if the baseline timed a stage with the same name.

--self: each curve is the parallel factorizer's own median time on one processor divided by
its median time at P processors, for the total and for every stage.

Needs matplotlib.
"""
import argparse
import csv
import statistics
import sys

SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac"]   # fixed order: total first, then stages as first timed
MARKERS = ["o", "s", "^", "D", "v"]
TEXT, MUTED, GRID = "#191919", "#666666", "#e6e6e6"


def medians(path, inp, log):
    rows = [r for r in csv.DictReader(open(path)) if r["input"] == inp]
    logs = sorted({r["log"] for r in rows})
    if log:
        rows = [r for r in rows if r["log"] == log]
    elif len(logs) > 1:
        sys.exit(f"{path} has runs of {inp} from {len(logs)} logs; pick one with --log:\n  " + "\n  ".join(logs))
    seen, t = [], {}
    for r in rows:
        t.setdefault((r["impl"], int(r["procs"]), r["what"]), []).append(float(r["seconds"]))
        if r["impl"] == "par" and r["what"] != "total" and r["what"] not in seen:
            seen.append(r["what"])
    return {k: statistics.median(v) for k, v in t.items()}, ["total"] + seen


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("csv")
    ap.add_argument("--input", required=True, help="the input file's name, as in the table's input column")
    ap.add_argument("--self", dest="self_", action="store_true", help="self-speedup instead of speedup against the baseline")
    ap.add_argument("--log", help="which log's runs to plot, when the table holds more than one")
    ap.add_argument("-o", "--out")
    a = ap.parse_args()

    med, names = medians(a.csv, a.input, a.log)
    procs = sorted({p for (impl, p, _) in med if impl == "par"})
    if not procs:
        sys.exit(f"no rows for input {a.input} with impl par in {a.csv}")
    if len(names) > len(SERIES):
        sys.exit(f"{len(names) - 1} stages is more than this plot draws; time at most {len(SERIES) - 1} stages")

    def base(what):
        return med.get(("par", 1, what)) if a.self_ else med.get(("fast", 1, what))

    curves = []
    for k, what in enumerate(names):
        b = base(what)
        pts = [(p, b / med[("par", p, what)]) for p in procs if b and med.get(("par", p, what))]
        if pts:
            curves.append((k, what, pts))
    if not curves:
        sys.exit("nothing to plot: the baseline row is missing (-impl fast at 1 processor, or par at 1 with --self)")

    kind = "self-speedup (parallel on 1 processor / parallel on P)" if a.self_ else "speedup against the sequential baseline"
    print(f"{a.input}: {kind}")
    print(f"{'':28}" + "".join(f"{'P=' + str(p):>10}" for p in procs))
    for _, what, pts in curves:
        d = dict(pts)
        print(f"{what:28}" + "".join(f"{d[p]:>10.2f}" if p in d else f"{'-':>10}" for p in procs))
    if not a.self_ and base("total") and med.get(("par", 1, "total")):
        print(f"overhead (parallel on 1 processor / baseline): {med[('par', 1, 'total')] / base('total'):.2f}")

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, ax = plt.subplots(figsize=(7.8, 4.4), dpi=200)
    top = max(procs)
    ax.plot([1, top], [1, top], color=MUTED, linewidth=1, linestyle=(0, (5, 4)), zorder=1)
    ax.annotate("ideal", (top, top), xytext=(-6, -2), textcoords="offset points", ha="right", va="top", color=MUTED, fontsize=9)
    ends = []
    for k, what, pts in curves:
        xs, ys = zip(*pts)
        ax.plot(xs, ys, color=SERIES[k], linewidth=2, marker=MARKERS[k], markersize=7, markeredgecolor="white",
                markeredgewidth=1.5, solid_capstyle="round", solid_joinstyle="round", label=what, zorder=3)
        ends.append([ys[-1], what, f"{ys[-1]:.1f}×"])
    # value labels at the line ends, nudged apart so they never sit on each other
    span = ax.get_ylim()[1] - ax.get_ylim()[0]
    ends.sort()
    at = None
    for e in ends:
        at = e[0] if at is None else max(e[0], at + 0.045 * span)
        e.append(at)
    for y, what, label, at in ends:
        ax.annotate(f"{what}  {label}", (top, at), xytext=(8, 0), textcoords="offset points", va="center", color=TEXT, fontsize=9)
    ax.set_xticks(procs)
    ax.set_xlabel("processors", color=TEXT)
    ax.set_ylabel("speedup", color=TEXT)
    ax.set_title(f"{a.input}: {kind}", color=TEXT, fontsize=10, loc="left")
    ax.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(GRID)
    ax.tick_params(colors=MUTED, labelsize=9)
    ax.set_xlim(0, top * 1.02)
    ax.set_ylim(bottom=0)
    if len(curves) > 1:
        ax.legend(frameon=False, fontsize=9, loc="upper left", labelcolor=TEXT)
    fig.subplots_adjust(left=0.08, right=0.66)
    out = a.out or f"results/speedup-{a.input}{'-self' if a.self_ else ''}.png"
    fig.savefig(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
