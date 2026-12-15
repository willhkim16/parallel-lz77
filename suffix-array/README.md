# Suffix array (reused)

`PrefixDoubling.sml` is the prefix-doubling suffix array by Lawrence Wang, from Parallel ML Bench:
<https://github.com/MPLLang/parallel-ml-bench>, file `mpl/bench/suffix-array/PrefixDoubling.sml`,
commit `342bfd3` (2025-12-08). MIT license, copied here as `LICENSE`.

It is the one part of the project that is not written for it. Both the sequential baseline and the
parallel version call it, through `SuffixArray.make : string -> int Seq.t` in `SuffixArray.sml`.

## What was changed (Nov 15, 2026)

In `PrefixDoubling.sml`, one change: three debug prints (`grain is`, `avgLen is`, `numGroups is`)
were removed. They ran once per round, inside the code being timed.

`SuffixArray.sml` is a wrapper added for this project. It covers two cases the suite's code gets
wrong, both found by comparing it with a brute-force sort:

| input | the suite's code | the wrapper |
| --- | --- | --- |
| shorter than 4 bytes (including empty) | raises `Div` | sorts the positions directly |
| ends in two or more zero bytes | wrong order among the suffixes inside that final run of zeros | rewrites those rows: they are the smallest suffixes, shortest first |

Why the first one happens: the suffix array sorts with `SampleSort.sort` from mpllib, and that
function divides by zero when it is given fewer than 4 elements.

Why the second one happens: the suite pads the end of the input with zero bytes when it packs the
first 4 bytes of each suffix. A real zero byte and the padding then look the same, and the last few
suffixes tie and are never separated. Example: six zero bytes should give `5 4 3 2 1 0`; the suite's
code gives `2 3 4 5 0 1`.

Text files are not affected. Binary files often end in zero bytes, so a binary input can be.

`make check-sa` runs the wrapper on 53 texts and 400 random inputs against a plain sort.

When it was written, the wrapper was also compared with a brute-force sort on inputs of length 0
to 40, on runs of one byte, on random inputs over 2, 4 and 256 symbols with and without zero
bytes, on every length of final zero run from 0 to 300 (1,100 cases, none failing), and on 1 MB
and 10 MB of the patent text plus a 10 MB input ending in 4,096 zero bytes (each sorted, and a
permutation of the positions).
