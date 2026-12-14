#!/usr/bin/env bash
# Time the factorizers on this machine. The raw output of every run goes to one file under
# results/, which scripts/collect.py turns into a table.
#
#   scripts/run.sh [options] FILE...
#     -p "1 8 32 64"   processor counts for the parallel factorizer
#     -i "seq par"     which programs (see build/main): seq and brute run on 1 processor only;
#                      par, par-walk, par-jump, par-sample-K and sa (the suffix array alone)
#                      run at every processor count
#     -r 5             timed runs of each
#     -w 0             seconds of warm-up runs before the timed ones
#     -n "grain 1000"  a label for this run (what you changed); it travels with every number
#     -l 2             refuse to start if the machine's load is above this
#     -f               time anyway on a busy machine
set -euo pipefail
cd "$(dirname "$0")/.."

PROCS="1 8 32 64"; IMPLS="seq par"; REPEAT=5; WARMUP=0; MAXLOAD=2; FORCE=0; LABEL=""
while getopts "p:i:r:w:l:n:fh" o; do
  case "$o" in
    p) PROCS="$OPTARG" ;; i) IMPLS="$OPTARG" ;; r) REPEAT="$OPTARG" ;; w) WARMUP="$OPTARG" ;;
    l) MAXLOAD="$OPTARG" ;; n) LABEL="$OPTARG" ;; f) FORCE=1 ;; *) sed -n 2,15p "$0"; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
[ $# -ge 1 ] || { sed -n 2,15p "$0"; exit 2; }
for f in "$@"; do [ -r "$f" ] || { echo "cannot read $f" >&2; exit 2; }; done

load=$(cut -d' ' -f1 /proc/loadavg)
if [ "$FORCE" = 0 ] && awk -v l="$load" -v m="$MAXLOAD" 'BEGIN { exit !(l > m) }'; then
  echo "This machine is busy: load $load is above $MAXLOAD, so the times would be wrong." >&2
  echo "Look at who is running what (htop), wait, or pass -f to time anyway." >&2
  exit 1
fi

make -s build/main
mkdir -p results
out="results/$(date +%Y%m%d-%H%M%S)-$(hostname -s).log"
{
  echo "# host $(hostname)"
  echo "# date $(date -Is)"
  echo "# cores $(nproc)"
  echo "# load $(cat /proc/loadavg)"
  echo "# commit $(git rev-parse --short HEAD 2>/dev/null || echo none)$(git diff --quiet 2>/dev/null || echo ' (uncommitted changes)')"
  echo "# options procs=[$PROCS] impls=[$IMPLS] repeat=$REPEAT warmup=$WARMUP"
  echo "# label $LABEL"
} > "$out"

for f in "$@"; do
  for impl in $IMPLS; do
    case "$impl" in par|par-*|sa) ps="$PROCS" ;; *) ps=1 ;; esac
    for p in $ps; do
      echo "run: $f  impl=$impl  procs=$p"
      echo "### file=$f impl=$impl procs=$p" >> "$out"
      ./build/main @mpl procs "$p" -- "$f" -impl "$impl" -repeat "$REPEAT" -warmup "$WARMUP" >> "$out" 2>&1 \
        || { echo "### FAILED" >> "$out"; echo "  failed (see $out)"; }
    done
  done
done
echo "raw output: $out"
echo "next: scripts/collect.py $out"
