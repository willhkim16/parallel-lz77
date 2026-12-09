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


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("logs", nargs="*")
    ap.add_argument("-o", "--out", default="results/times.csv")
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
    groups, labels = {}, {}
    for log, label, host, inp, _, impl, procs, _, what, sec in rows:
        groups.setdefault((log, inp, impl, procs, what), []).append(sec)
        labels[log] = label
    last = None
    for (log, inp, impl, procs, what), secs in sorted(groups.items(), key=lambda kv: (kv[0][0], kv[0][1], kv[0][2], kv[0][3], kv[0][4] != "total", kv[0][4])):
        if log != last:
            print(f"\n{log}" + (f"   label: {labels[log]}" if labels[log] else ""))
            print(f"  {'input':24} {'impl':6} {'procs':>5}  {'what':28} {'runs':>4} {'median s':>9} {'min s':>9}")
            last = log
        print(f"  {inp:24} {impl:6} {procs:>5}  {what:28} {len(secs):>4} {statistics.median(secs):>9.4f} {min(secs):>9.4f}")
    for b in bad:
        print("LEFT OUT:", b, file=sys.stderr)
    print(f"wrote {a.out}: {len(rows)} rows" + (f", {len(bad)} run(s) left out" if bad else ""))


if __name__ == "__main__":
    main()
