#!/usr/bin/env python3
"""Compare the parses: one stage's time at every processor count, one line per program.

    scripts/compare.py results/times.csv --input cit-10mb.txt
    scripts/compare.py results/times.csv --input cit-10mb.txt --what total
    scripts/compare.py ... --impls "par-walk par-sample-256" -o plot.png
    scripts/compare.py ... --log-y         (a log scale for seconds, when the times span decades)

Each line is one program from the table's impl column (par-walk, par-jump, par-sample-256, ...)
and each point is its median time in seconds at P processors. By default the time is that of
the parse, the last stage, whatever the program calls it (walk, jump or sample). --what total
compares whole runs, and --what "longest match" compares any other stage by name.

Needs matplotlib.
"""
import argparse
import csv
import statistics
import sys

SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac"]   # fixed order: programs as first timed
MARKERS = ["o", "s", "^", "D", "v"]
TEXT, MUTED, GRID = "#191919", "#666666", "#e6e6e6"
PARSES = ("walk", "jump", "sample")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("csv")
    ap.add_argument("--input", required=True, help="the input file's name, as in the table's input column")
    ap.add_argument("--what", default="parse", help='"parse" (default), "total", or a stage name')
    ap.add_argument("--impls", help="which programs, in order; default every par-... in the table")
    ap.add_argument("--log", help="which log's runs to plot, when the table holds more than one")
    ap.add_argument("--log-y", dest="logy", action="store_true", help="draw seconds on a log scale")
    ap.add_argument("-o", "--out")
    a = ap.parse_args()

    rows = [r for r in csv.DictReader(open(a.csv)) if r["input"] == a.input]
    logs = sorted({r["log"] for r in rows})
    if a.log:
        rows = [r for r in rows if r["log"] == a.log]
    elif len(logs) > 1:
        sys.exit(f"{a.csv} has runs of {a.input} from {len(logs)} logs; pick one with --log:\n  " + "\n  ".join(logs))

    def wanted(what):
        return what in PARSES if a.what == "parse" else what == a.what

    impls, t = [], {}
    for r in rows:
        if not r["impl"].startswith("par-") or not wanted(r["what"]):
            continue
        if r["impl"] not in impls:
            impls.append(r["impl"])
        t.setdefault((r["impl"], int(r["procs"])), []).append(float(r["seconds"]))
    if a.impls:
        missing = [i for i in a.impls.split() if i not in impls]
        if missing:
            sys.exit(f"no rows for {', '.join(missing)} with input {a.input} in {a.csv}")
        impls = a.impls.split()
    if not impls:
        sys.exit(f"no rows for input {a.input} from a par-... program in {a.csv}")
    if len(impls) > len(SERIES):
        sys.exit(f"{len(impls)} programs is more than this plot draws; pick at most {len(SERIES)} with --impls")
    med = {k: statistics.median(v) for k, v in t.items()}
    procs = sorted({p for (i, p) in med if i in impls})

    title = f"{a.input}: seconds for {'the parse' if a.what == 'parse' else a.what}, median of the runs"
    print(title)
    print(f"{'':20}" + "".join(f"{'P=' + str(p):>10}" for p in procs))
    for i in impls:
        print(f"{i:20}" + "".join(f"{med[(i, p)]:>10.4f}" if (i, p) in med else f"{'-':>10}" for p in procs))

    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, ax = plt.subplots(figsize=(7.8, 4.4), dpi=200)
    top, ends = max(procs), []
    for k, i in enumerate(impls):
        pts = [(p, med[(i, p)]) for p in procs if (i, p) in med]
        xs, ys = zip(*pts)
        ax.plot(xs, ys, color=SERIES[k], linewidth=2, marker=MARKERS[k], markersize=7, markeredgecolor="white",
                markeredgewidth=1.5, solid_capstyle="round", solid_joinstyle="round", label=i, zorder=3)
        ends.append([ys[-1], i, f"{ys[-1]:.3f} s"])
    # value labels at the line ends, nudged apart so they never sit on each other
    ends.sort()
    at = None
    if a.logy:
        ax.set_yscale("log")
        lo, hi = ax.get_ylim()
        step = (hi / lo) ** 0.055
        for e in ends:
            at = e[0] if at is None else max(e[0], at * step)
            e.append(at)
    else:
        ax.set_ylim(bottom=0)
        span = ax.get_ylim()[1] - ax.get_ylim()[0]
        for e in ends:
            at = e[0] if at is None else max(e[0], at + 0.055 * span)
            e.append(at)
    for _, i, label, at in ends:
        ax.annotate(f"{i}  {label}", (top, at), xytext=(8, 0), textcoords="offset points", va="center", color=TEXT, fontsize=9)
    ax.set_xticks(procs)
    ax.set_xlabel("processors", color=TEXT)
    ax.set_ylabel("seconds (log scale)" if a.logy else "seconds", color=TEXT)
    if a.logy:
        from matplotlib.ticker import FuncFormatter
        ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:g}"))
        # between the powers of ten, label only 2 and 5
        ax.yaxis.set_minor_formatter(FuncFormatter(lambda v, _: f"{v:g}" if f"{v:e}"[0] in "25" else ""))
    ax.set_title(title, color=TEXT, fontsize=10, loc="left")
    ax.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(GRID)
    ax.tick_params(which="both", colors=MUTED, labelsize=9)
    ax.set_xlim(0, top * 1.02)
    if len(impls) > 1:
        ax.legend(frameon=False, fontsize=9, loc="upper right", labelcolor=TEXT)
    fig.subplots_adjust(left=0.1, right=0.66)
    out = a.out or f"results/compare-{a.what.replace(' ', '-')}-{a.input}.png"
    fig.savefig(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
