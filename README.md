# parallel-lz77

Parallel LZ77 factorization in [MaPLe](https://github.com/MPLLang/mpl), after Shun and Zhao,
"Practical Parallel Lempel-Ziv Factorization" (DCC 2013).

On 64 cores it factorizes 10 MB of text in about 1 s. That is about 17 times faster than a
sequential version of the same pipeline, and 24 times faster than itself on one core.

![Self-speedup of the whole run and of each stage, 1 to 64 cores](docs/speedup.png)

## Quick start

Needs `mpl` and [`smlpkg`](https://github.com/diku-dk/smlpkg).

```
make lib                                        # fetch mpllib, once
make                                            # build/main
./build/main @mpl procs 64 -- FILE -impl par
```

It prints the seconds for each stage and for the whole run, then MaPLe's runtime statistics, then
the number of factors and `roundtrip ok`: it decodes its own output and compares it with the
input. The factors are not written to a file. The other programs and options are listed at the
top of `main.sml`.

## What it computes

The greedy factorization with an unbounded window. Each factor is one literal byte, or a copy
of the longest match that starts anywhere earlier. For `abracadabra`:

![abracadabra cut into eight factors: five literals and three copies](docs/factors.png)

## How it works

The sequential version and a brute-force reference are in `lz77.sml`. The parallel version is in
`lz77_par.sml`.

1. **Suffix array.** Reused, see [Credits](#credits).
2. **Nearest smaller values** in the suffix array give every position two candidate matches.
   A min tree replaces the usual stack.
3. **Longest match.** Each position is compared with its candidates. Positions are handled in
   blocks, and inside a block each one starts from the previous position's length minus one.
4. **Parse.** The factors are the positions reached from position 0 by hopping a factor at a
   time. There are three versions: a sequential walk, pointer jumping, and pointer jumping
   over every 256th position with the gaps filled in afterwards (the default).

## Results

Timed on four AMD Opteron 6272, 64 cores, built with MaPLe at commit `ca92f64`. `seq` is this
project's own sequential baseline, run on one core: the same suffix array, then plain loops. It
is not a tuned sequential LZ77. Two speedups are given: over `seq`, which is `seq`'s time
divided by the parallel time on 64 cores, and self-speedup, which is the parallel program's own
time on one core divided by its time on 64. Each time is the median of 5 runs. The inputs are
listed in [`INPUTS.md`](INPUTS.md).

On 10 MB of patent citation text, with each of the three parses:

| | `-impl` | 1 core (s) | 64 cores (s) | over `seq` | self-speedup |
| --- | --- | --- | --- | --- | --- |
| sequential baseline | `seq` | 17.11 |  |  |  |
| parallel, sequential walk | `par-walk` | 22.38 | 1.26 | 13.5× | 17.7× |
| parallel, pointer jumping | `par-jump` | 29.50 | 1.48 | 11.6× | 20.0× |
| parallel, jumping over samples (the default) | `par` | 24.35 | 1.00 | 17.1× | 24.3× |

Times move by a few percent from one sitting to the next. Two other sittings, on a second
machine of the same kind, gave `par` 16.8× and 17.3× over `seq`.

Most of what is left at 64 cores is the suffix array, which is reused code:

![Seconds in each stage on 64 cores](docs/stages.png)

The same split on five more 10 MB inputs, with `seq` on one core and `par` on 64. The last two
columns are from the run with the median total, so they add up to it.

| input | `seq` (s) | `par` (s) | over `seq` | suffix array (s) | other stages (s) |
| --- | --- | --- | --- | --- | --- |
| patent text | 17.11 | 1.00 | 17.1× | 0.70 | 0.30 |
| English text | 30.40 | 1.58 | 19.3× | 1.31 | 0.26 |
| DNA | 21.27 | 0.97 | 21.9× | 0.70 | 0.27 |
| speech audio | 13.74 | 0.72 | 19.0× | 0.41 | 0.31 |
| random bytes | 11.44 | 0.70 | 16.3× | 0.33 | 0.38 |
| one letter, repeated | 36.24 | 15.28 | 2.4× | 14.50 | 0.78 |

One repeated letter is the worst case, and the time is in the suffix array. It sorts by doubling
prefixes, and on this input most suffixes stay tied until the last rounds.

On 100 MB of the patent text, `seq` takes 220.4 s and `par` takes 10.56 s on 64 cores, which is
20.9× over `seq`. That is the median of 3 runs.

To reproduce, with `cit-Patents.txt` downloaded from SNAP:

```
scripts/make-inputs.py --cit cit-Patents.txt      # build the inputs under data/

scripts/run.sh -p "1 2 4 8 16 32 48 64" -i "seq par par-walk par-jump" data/cit-10mb.txt
scripts/collect.py                                # a summary, with a bar of each run's stages
scripts/plot.py results/times.csv --input cit-10mb.txt --self

scripts/run.sh -p 64 -i "seq par" data/sweep-english.txt data/sweep-dna.txt \
    data/sweep-audio.wav data/sweep-random.bin data/sweep-repetitive.txt
scripts/collect.py

scripts/run.sh -p 64 -r 3 -i "seq par" data/cit-100mb.txt
scripts/collect.py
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
