# parallel-lz77

Parallel LZ77 factorization in [MaPLe](https://github.com/MPLLang/mpl), following
Shun and Zhao, "Practical Parallel Lempel-Ziv Factorization" (DCC 2013).

The factorization is the greedy one with an unbounded window. Each factor is either a
literal byte or a copy of the longest match that starts anywhere earlier in the text.
For `abracadabra`:

```
Lit a
Lit b
Lit r
Copy (1, 3)
Lit c
Copy (1, 5)
Lit d
Copy (4, 7)
```

`Copy (4, 7)` means: copy 4 bytes starting 7 positions back.

## Status

Work in progress. The sequential factorizer is timed in [Results](#results). There are no
parallel timings yet.

| Stage | State |
| --- | --- |
| Decoder and brute-force factorizer (the reference) | done |
| Suffix array | reused, see [`suffix-array/`](suffix-array/README.md) |
| Nearest smaller values, sequential | done |
| Sequential factorizer | done |
| Nearest smaller values, parallel | done |
| Longest earlier match, parallel | done |
| Parse by pointer jumping | not started |
| Speedup measurements | not started |

## Build

Needs `mpl` and [`smlpkg`](https://github.com/diku-dk/smlpkg).

```
make lib      # fetch mpllib, once
make demo     # factorize abracadabra with the brute-force reference and print the factors
make          # build the timing program, build/main
```

## Checks

Every stage has a check that runs it on a fixed set of inputs and compares the output
with expected answers in `test/expected.sml`. A failure names the input and the first
position that differs.

```
make check-nsv    # one stage
make check-all    # every stage, stopping at the first one that is not written yet
```

The checks are `sa`, `nsv`, `seq`, `nsv-par`, `match`, `match-blocks`, `walk`, `jump` and
`sample`. A stage that is not written yet reports `NOT CONNECTED`.

## Timing a file

```
./build/main FILE -impl seq
./build/main @mpl procs 8 -- FILE -impl par
```

`-impl` picks the implementation: `seq` (sequential), `par` (parallel), `brute` (the
reference, small files only) or `sa` (the suffix array alone). The program decodes its
own output and compares it with the input. With `-expect FACTORS` it also compares the
factors with a list of expected ones. `-repeat N` sets the number of timed runs.

## Results

The sequential factorizer (`-impl seq`) on one processor of an AMD Ryzen 9 7900X. Each
number is the median of 5 timed runs after 2 seconds of warm-up, in seconds. The inputs are
the first bytes of `cit-Patents.txt` (see [`INPUTS.md`](INPUTS.md)).

| Input bytes | Total | Suffix array | Nearest smaller values | Walk | Factors |
| --- | --- | --- | --- | --- | --- |
| 100,000 | 0.0281 | 0.0252 | 0.0024 | 0.0005 | 16,846 |
| 1,000,000 | 0.3342 | 0.2902 | 0.0395 | 0.0047 | 144,595 |
| 10,000,000 | 4.6289 | 3.9634 | 0.5882 | 0.0772 | 1,286,227 |

The reused suffix array takes 86 to 90 percent of the time. Ten times the input costs
about 12 times the seconds from the first row to the second and about 14 times from the
second to the third, so the pipeline is somewhat worse than linear on these inputs.

The command for one row:

```
./build/main data/cit-1mb.txt -warmup 2 -repeat 5 -expect data/cit-1mb.factors
```

## Inputs and experiments

The input files are too large to commit. `scripts/make-inputs.py` downloads or generates
them into `data/`, and [`INPUTS.md`](INPUTS.md) records each file's source and SHA-256.

```
scripts/run.sh data/cit-10mb.txt     # time each implementation at several processor counts
scripts/collect.py                   # turn the newest log into results/times.csv
scripts/plot.py results/times.csv --input cit-10mb.txt
```

## Layout

| Path | What it is |
| --- | --- |
| `lz77.sml` | the decoder, the brute-force reference and the sequential factorizer |
| `lz77_par.sml` | the parallel factorizer |
| `connect.sml` | names each stage and its type, for the checks and the timing program |
| `main.sml` | the timing program |
| `demo.sml` | small sample runs |
| `stage.sml` | times one stage |
| `suffix-array/` | the reused suffix array and its wrapper |
| `test/` | the checks and their expected answers |
| `scripts/` | input files, experiment runs, the speedup plot |

## Reused code

`suffix-array/PrefixDoubling.sml` is the prefix-doubling suffix array by Lawrence Wang,
from [Parallel ML Bench](https://github.com/MPLLang/parallel-ml-bench), the MaPLe
developers' benchmark suite. It is under the MIT license. What was changed, and why, is in
[`suffix-array/README.md`](suffix-array/README.md).

## License

MIT. See [`LICENSE`](LICENSE). The code from Parallel ML Bench has its own license file,
[`suffix-array/LICENSE`](suffix-array/LICENSE).
