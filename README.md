# parallel-lz77

Parallel LZ77 factorization in [MaPLe](https://github.com/MPLLang/mpl), after Shun and Zhao,
"Practical Parallel Lempel-Ziv Factorization" (DCC 2013).

On 64 cores it factorizes 10 MB of text in about 1 s, 16 to 17 times faster than a sequential
version of the same pipeline.

![Speedup against the sequential baseline, 1 to 64 cores](docs/speedup.png)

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
is not a tuned sequential LZ77. A speedup is `seq`'s time over the parallel time. Times are
seconds, the median of 5 runs. The inputs are listed in [`INPUTS.md`](INPUTS.md).

On 10 MB of patent citation text, with each of the three parses:

| | `-impl` | 1 core (s) | 64 cores (s) | speedup |
| --- | --- | --- | --- | --- |
| sequential baseline | `seq` | 17.08 |  |  |
| parallel, sequential walk | `par-walk` | 22.40 | 1.22 | 14.0× |
| parallel, pointer jumping | `par-jump` | 29.06 | 1.42 | 12.0× |
| parallel, jumping over samples (the default) | `par` | 23.54 | 1.01 | 16.8× |

Times on this machine move by a few percent from one sitting to the next. Another sitting the
same afternoon gave `par` 0.99 s, which is 17.3×.

Most of what is left at 64 cores is the suffix array, which is reused code:

![Seconds in each stage on 64 cores](docs/stages.png)

The same split on three more 10 MB inputs, with `seq` on one core and `par` on 64. The last three
rows are medians of 3 runs.

| input | `seq` (s) | `par` (s) | speedup | suffix array (s) | other stages (s) |
| --- | --- | --- | --- | --- | --- |
| patent text | 17.08 | 1.01 | 16.8× | 0.70 | 0.30 |
| English text | 30.27 | 1.54 | 19.7× | 1.28 | 0.26 |
| DNA | 21.41 | 0.95 | 22.6× | 0.69 | 0.27 |
| one letter, repeated | 36.09 | 14.73 | 2.5× | 14.00 | 0.73 |

One repeated letter is the worst case, and the time is in the suffix array. It sorts by doubling
prefixes, and on this input most suffixes stay tied until the last rounds.

To reproduce, with `cit-Patents.txt` downloaded from SNAP:

```
scripts/make-inputs.py --cit cit-Patents.txt      # build the inputs under data/

scripts/run.sh -i "seq par par-walk par-jump" data/cit-10mb.txt
scripts/collect.py                                # a summary, with a bar of each run's stages
scripts/plot.py results/times.csv --input cit-10mb.txt

scripts/run.sh -p 64 -r 3 -i "seq par" \
    data/sweep-english.txt data/sweep-dna.txt data/sweep-repetitive.txt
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
