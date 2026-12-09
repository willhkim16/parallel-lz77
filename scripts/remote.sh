#!/usr/bin/env bash
# Run on a bigger machine without keeping anything there: send a copy, run, fetch the results.
#
#   scripts/remote.sh send  HOST     copy this folder to HOST:run/parallel-lz77 (an exact mirror)
#   scripts/remote.sh fetch HOST     copy HOST:run/parallel-lz77/results back into results/
#   scripts/remote.sh clean HOST     delete the copy on HOST
#
# HOST is an ssh name. Between send and fetch, log in to HOST yourself and run, inside tmux:
#
#   cd run/parallel-lz77 && make build/main && scripts/run.sh data/cit-1mb.txt data/cit-10mb.txt
#
# Binaries are never sent: the other machine builds with its own compiler. The corpus downloads
# and .git stay here.
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -eq 2 ] || { sed -n 2,13p "$0"; exit 2; }
cmd="$1"; host="$2"; there="run/parallel-lz77"
case "$host" in */*) target="$host/$there"; sh() { bash -c "cd '$host' && $1"; } ;;     # a local folder, for trying this script out
                *) target="$host:$there";   sh() { ssh "$host" "$1"; } ;;
esac
case "$cmd" in
  send)
    sh "mkdir -p $there"
    rsync -a --delete --exclude build/ --exclude .git/ --exclude data/downloads/ --exclude results/ ./ "$target/"
    echo "sent to $target ($(du -sh --exclude=build --exclude=.git --exclude=data/downloads --exclude=results . | cut -f1))"
    echo "next: ssh $host, then: cd $there && make build/main && scripts/run.sh data/cit-1mb.txt data/cit-10mb.txt" ;;
  fetch)
    mkdir -p results
    rsync -a "$target/results/" results/
    echo "fetched into results/:"; ls -1t results | head -5
    echo "next: scripts/collect.py results/*.log" ;;
  clean)
    sh "rm -rf $there"
    echo "removed $target" ;;
  *) sed -n 2,13p "$0"; exit 2 ;;
esac
