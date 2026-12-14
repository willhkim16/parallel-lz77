# parallel-lz77

Parallel LZ77 factorization in [MaPLe](https://github.com/MPLLang/mpl), after Shun and Zhao,
"Practical Parallel Lempel-Ziv Factorization" (DCC 2013).

On 64 cores it factorizes 10 MB of text in 1.1 s, 15.7 times faster than a sequential version
of the same pipeline.

![Speedup against the sequential baseline, 1 to 64 cores](docs/speedup.png)

## Quick start

Needs `mpl` and [`smlpkg`](https://github.com/diku-dk/smlpkg).

```
make lib                                        # fetch mpllib, once
make                                            # build/main
./build/main @mpl procs 64 -- FILE -impl par
```

The program decodes its own output and compares it with the input.

## What it computes

The greedy factorization with an unbounded window. Each factor is one literal byte, or a copy
of the longest match that starts anywhere earlier. For `abracadabra`:

![abracadabra cut into eight factors: five literals and three copies](docs/factors.png)

## How it works

1. **Suffix array.** Reused, see [Credits](#credits).
2. **Nearest smaller values** in the suffix array give every position two candidate matches.
   A min tree replaces the usual stack.
3. **Longest match.** Each position is compared with its candidates. Positions are handled in
   blocks, and inside a block each one starts from the previous position's length minus one.
4. **Parse.** The factors are the positions reached from position 0 by hopping a factor at a
   time. There are three versions: a sequential walk, pointer jumping, and pointer jumping
   over every 256th position with the gaps filled in afterwards (the default).

## Results

10 MB of patent citation text (see [`INPUTS.md`](INPUTS.md)) on four AMD Opteron 6272, 64 cores.
Seconds, median of 5 runs.

| | `-impl` | 1 core | 64 cores | speedup |
| --- | --- | --- | --- | --- |
| sequential baseline | `seq` | 17.28 | | |
| parallel, sequential walk | `par-walk` | 22.74 | 1.24 | 13.9× |
| parallel, pointer jumping | `par-jump` | 30.22 | 1.47 | 11.7× |
| parallel, jumping over samples | `par-sample-256` | 23.80 | 1.10 | 15.7× |

The suffix array is about two thirds of the 64-core run.

![Seconds in each stage on 64 cores](docs/stages.png)

To reproduce, with `cit-Patents.txt` downloaded from SNAP:

```
scripts/make-inputs.py --cit cit-Patents.txt      # build the inputs under data/
scripts/run.sh -i "seq par-walk par-jump par-sample-256" data/cit-10mb.txt
scripts/collect.py                                # newest log -> results/times.csv
scripts/plot.py results/times.csv --input cit-10mb.txt --impl par-sample-256
```

## Tests

```
make check-all
```

Every stage is run on 53 small texts and compared with expected answers.

## Credits

`suffix-array/PrefixDoubling.sml` is the prefix-doubling suffix array by Lawrence Wang, from
[Parallel ML Bench](https://github.com/MPLLang/parallel-ml-bench), under the MIT license. It is
called through a small wrapper; [`suffix-array/README.md`](suffix-array/README.md) says why.

MIT. See [`LICENSE`](LICENSE).
