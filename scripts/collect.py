#!/usr/bin/env python3
"""Turn the raw output of scripts/run.sh into one table (CSV).

    scripts/collect.py                            the newest log in results/ -> results/times.csv
    scripts/collect.py LOG...                     those logs
    scripts/collect.py -o FILE.csv LOG...

One row per timed run and per thing timed:
    log, label, host, input, bytes, impl, procs, run, what, seconds
`what` is "total" for the whole factorizer, or the name given to Stage.run for one stage.
`label` is what scripts/run.sh was given with -n. Runs from different logs are never mixed:
the summary has one block per log, and scripts/plot.py reads one log at a time.
Warm-up runs are left out. A run whose roundtrip or expected-factors check failed is left out
and reported.

It also prints a summary: for each program and processor count, the median seconds, the speedup
against `seq` in the same log, and a bar of where the time went by stage. --detail adds every
stage's seconds.
"""
import argparse
import csv
import glob
import os
import re
import statistics
import sys


def parse(path):
    rows, bad = [], []
    host, label, cur, stages, run = "?", "", None, [], 0
    log = os.path.basename(path)
    for line in open(path, errors="replace"):
        line = line.rstrip("\n")
        if line.startswith("# host "):
            host = line[7:].strip()
        elif line.startswith("# label"):
            label = line[7:].strip()
        elif line.startswith("### file="):
            m = re.match(r"### file=(.*) impl=(\S+) procs=(\d+)$", line)
            cur = {"input": os.path.basename(m.group(1)), "impl": m.group(2), "procs": int(m.group(3)), "bytes": "", "rows": []}
            stages, run = [], 0
        elif cur is None:
            continue
        elif line.startswith("bytes "):
            cur["bytes"] = line.split()[1]
        elif line.startswith("stage "):
            name, sec = line[6:].rsplit(" ", 1)
            stages.append((name, float(sec.rstrip("s"))))
        elif line.startswith("warmup_run "):
            stages = []
        elif re.match(r"time \d", line):
            run += 1
            for name, sec in stages + [("total", float(line.split()[1].rstrip("s")))]:
                cur["rows"].append([log, label, host, cur["input"], cur["bytes"], cur["impl"], cur["procs"], run, name, sec])
            stages = []
        elif line in ("roundtrip ok", "suffix array ok"):
            rows += cur["rows"]
            cur["rows"] = []
        elif "FAILED" in line or line.startswith("not connected"):
            bad.append(f'{cur["input"]} impl={cur["impl"]} procs={cur["procs"]}: {line.strip("# ")}')
            cur["rows"] = []
    return rows, bad


# ---------------------------------------------------------------- the summary on the terminal
#
# One section per log and input. A row is one program at one processor count: its median seconds,
# how many times faster than the baseline that is, and a bar of where the time went, stage by
# stage in pipeline order. Colour is used only when the output is a terminal.

# Where a stage sits in the pipeline. The baseline finds matches and parses in one stage, drawn
# as longest match; every other name (walk, jump, sample) is a parse.
SLOTS = {"suffix array": 0, "nearest smaller values": 1, "longest match": 2, "match and parse": 2}
STAGES = ("suffix array", "nearest smaller values", "longest match", "parse")
SHADES = "█▒▓░"          # without colour: dark, light, medium, lightest, so neighbours differ
RGB = ((244, 114, 48), (0, 184, 148), (242, 166, 0), (238, 127, 172))     # the plots' colours for the same stages
ANSI256 = (208, 36, 214, 211)                # nearest to those, for terminals without 24-bit colour
BAR = 40                                     # characters in a bar: one is 2.5 percent, four are 10

# The ruler over the bars. A mark is a thin line on the left edge of its character cell, which is
# where a block character starts. (Box-drawing lines sit mid-cell and would be half a character off.)
TICKS = "\u258f   " * 10 + "\u258f"


def tick_labels(width=BAR):
    """The numbers over every second tick, each centred on its tick. The line starts one column
    before the bar does. A tick is the left edge of a cell, so a label can sit exactly on it only
    if its width is even: hence 0% and 100% at the ends and bare numbers between."""
    line = [" "] * (width + 4)
    for percent in range(0, 101, 20):
        label = f"{percent}%" if percent in (0, 100) else str(percent)
        start = 1 + width * percent // 100 - len(label) // 2
        line[start:start + len(label)] = label
    return "".join(line).rstrip()


class Paint:
    """Terminal styling, or none of it when `on` is false."""

    def __init__(self, on):
        self.on = on
        self.deep = os.environ.get("COLORTERM", "") in ("truecolor", "24bit")

    def dim(self, s):
        return f"\033[2m{s}\033[0m" if self.on else s

    def bold(self, s):
        return f"\033[1m{s}\033[0m" if self.on else s

    def stage(self, slot, n=1):
        """n characters of a bar for the stage in this pipeline slot."""
        if not self.on:
            return SHADES[slot] * n
        code = "38;2;%d;%d;%d" % RGB[slot] if self.deep else "38;5;%d" % ANSI256[slot]
        return f"\033[{code}m{chr(0x2588) * n}\033[0m"


def stacked(stages, paint, width=BAR):
    """One bar for one run: stages = {name: median seconds}. Each stage gets its share of `width`
    characters, in pipeline order. Every stage gets at least one character, so a small one still
    shows, and the rounding is settled so the bar is always `width` long."""
    parts = sorted(((SLOTS.get(name, 3), sec) for name, sec in stages.items()))
    whole = sum(sec for _, sec in parts)
    exact = [width * sec / whole for _, sec in parts]
    cells = [max(1, int(x)) for x in exact]
    while sum(cells) < width:                         # hand out what rounding down left over
        i = max(range(len(parts)), key=lambda i: exact[i] - cells[i])
        cells[i] += 1
    while sum(cells) > width:                         # take back what the one-character floor added
        i = max(range(len(parts)), key=lambda i: cells[i] - exact[i] if cells[i] > 1 else -1)
        cells[i] -= 1
    return "".join(paint.stage(slot, n) for (slot, _), n in zip(parts, cells))


def summary(groups, labels, sizes, paint):
    """Print the sections. groups = {(log, input, impl, procs, what): [seconds]}."""
    runs = {}
    for (log, inp, impl, procs, what), secs in groups.items():
        runs.setdefault((log, inp), {}).setdefault(impl, {}).setdefault(procs, {})[what] = statistics.median(secs)
    note = "  seq finds matches and parses in one stage, drawn here as longest match."
    seen_log, owed = None, False                     # owed: this log drew a baseline bar, so it gets the note
    for (log, inp), programs in sorted(runs.items()):
        if log != seen_log:
            if owed:
                print(paint.dim(note))
            print("\n" + paint.bold(log))
            if labels.get(log):
                print(paint.dim(labels[log]))
            print("\n  " + "   ".join(f"{paint.stage(i)} {name}" for i, name in enumerate(STAGES)))
            seen_log, owed = log, False
        counts = sorted({len(secs) for (l, i, _, _, what), secs in groups.items() if (l, i, what) == (log, inp, "total")})
        many = f"{counts[0]} runs" if len(counts) == 1 else f"{counts[0]} to {counts[-1]} runs"
        print(f"\n  {paint.bold(inp)}   " + paint.dim(f"{int(sizes.get((log, inp), 0)):,} bytes, medians of {many}"))
        base = next((m.get("total") for procs, m in programs.get("seq", {}).items() if int(procs) == 1), None)
        # the baseline first, then the fastest program at its highest processor count
        order = sorted(programs, key=lambda impl: (impl != "seq", programs[impl][max(programs[impl], key=int)].get("total", 0)))
        wide = max(len("program"), *(len(impl) for impl in order))
        gap = " " * (2 + wide + 1 + 5 + 2 + 9 + 1 + 8 + 3)
        drawn = any(len(m) > 2 for per in programs.values() for m in per.values())
        owed = owed or (drawn and "seq" in programs)
        print(paint.dim(f"  {'program':{wide}} {'cores':>5}  {'seconds':>9} {'speedup':>8}  " + (tick_labels() if drawn else "")))
        if drawn:
            print(paint.dim(gap + TICKS))
        for impl in order:
            for n, procs in enumerate(sorted(programs[impl], key=int)):
                med = programs[impl][procs]
                if "total" not in med:
                    continue
                stages = {w: v for w, v in med.items() if w != "total"}
                faster = "" if impl == "seq" or not base else f"{base / med['total']:.1f}\u00d7"
                name = paint.bold(f"{impl:{wide}}") if n == 0 else " " * wide
                bar = stacked(stages, paint) if len(stages) > 1 else ""
                print(f"  {name} {procs:>5}  {med['total']:>9.3f} {faster:>8}   {bar}")
            print()
    if owed:
        print(paint.dim(note))


def detail(groups, labels):
    """Every stage of every run on its own line, with its share of that run's total."""
    last = None
    wide = max([len(k[2]) for k in groups] + [4])
    for (log, inp, impl, procs, what), secs in sorted(groups.items(), key=lambda kv: (kv[0][0], kv[0][1], kv[0][2], kv[0][3], kv[0][4] != "total", kv[0][4])):
        if log != last:
            print(f"\n{log}" + (f"   label: {labels[log]}" if labels[log] else ""))
            print(f"  {'input':24} {'impl':{wide}} {'procs':>5}  {'what':28} {'runs':>4} {'median s':>9} {'min s':>9} {'of total':>9}")
            last = log
        whole = groups.get((log, inp, impl, procs, "total"))
        share = "" if what == "total" or not whole else f"{100 * statistics.median(secs) / statistics.median(whole):.0f}%"
        print(f"  {inp:24} {impl:{wide}} {procs:>5}  {what:28} {len(secs):>4} {statistics.median(secs):>9.4f} {min(secs):>9.4f} {share:>9}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("logs", nargs="*")
    ap.add_argument("-o", "--out", default="results/times.csv")
    ap.add_argument("--detail", action="store_true", help="also print every stage of every run on its own line")
    ap.add_argument("--color", choices=("auto", "always", "never"), default="auto",
                    help="colour the bars: auto (only on a terminal, the default), always or never")
    a = ap.parse_args()
    if not a.logs:
        found = sorted(glob.glob("results/*.log"), key=os.path.getmtime)
        if not found:
            sys.exit("no logs in results/; run scripts/run.sh first")
        a.logs = found[-1:]
    rows, bad = [], []
    for p in a.logs:
        r, b = parse(p)
        rows += r
        bad += b
    os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    with open(a.out, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["log", "label", "host", "input", "bytes", "impl", "procs", "run", "what", "seconds"])
        w.writerows(rows)
    groups, labels, sizes = {}, {}, {}
    for log, label, host, inp, size, impl, procs, _, what, sec in rows:
        groups.setdefault((log, inp, impl, procs, what), []).append(sec)
        labels[log], sizes[(log, inp)] = label, size
    colour = a.color == "always" or (a.color == "auto" and sys.stdout.isatty()
                                     and "NO_COLOR" not in os.environ and os.environ.get("TERM") != "dumb")
    if a.detail:
        detail(groups, labels)
    summary(groups, labels, sizes, Paint(colour))
    for b in bad:
        print("LEFT OUT:", b, file=sys.stderr)
    print(f"wrote {a.out}: {len(rows)} rows" + (f", {len(bad)} run(s) left out" if bad else "")
          + ("" if a.detail else ". Every stage's seconds: add --detail"))


if __name__ == "__main__":
    main()
