#!/usr/bin/env python3
"""Build the input files under data/ and record where each one came from in INPUTS.md.

    scripts/make-inputs.py                      the five sweep inputs, 10 MB each
    scripts/make-inputs.py --cit PATH           also the 100 KB, 1 MB, 10 MB and 100 MB prefixes of PATH
                                                (cit-Patents.txt from the SNAP collection)

Sweep inputs:
    repetitive   one letter, repeated                         generated here
    random       uniformly random bytes, fixed seed           generated here
    dna          4-letter alphabet                            Pizza&Chili corpus
    english      English text                                 Pizza&Chili corpus
    wav          16-bit PCM speech, 8 kHz mono                Open Speech Repository

Downloads are kept in data/downloads/ and reused. Nothing under data/ is tracked by git;
INPUTS.md is, so that a reader can rebuild the same bytes.
"""
import argparse
import datetime
import gzip
import hashlib
import os
import random
import struct
import sys
import urllib.request

SIZE = 10_000_000
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(HERE, "data")
DL = os.path.join(DATA, "downloads")
PIZZA = "http://pizzachili.dcc.uchile.cl/texts"
OSR = "http://www.voiptroubleshooter.com/open_speech/american/OSR_us_000_%04d_8k.wav"
OSR_IDS = list(range(10, 20)) + list(range(30, 38)) + list(range(57, 62))
SEED = 20261205


def fetch(url, name):
    path = os.path.join(DL, name)
    if not os.path.exists(path):
        print("  downloading", url)
        req = urllib.request.Request(url, headers={"User-Agent": "make-inputs"})
        with urllib.request.urlopen(req, timeout=300) as r, open(path + ".part", "wb") as f:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                f.write(chunk)
        os.rename(path + ".part", path)
    return path


def write(name, data, source, how, rows):
    path = os.path.join(DATA, name)
    with open(path, "wb") as f:
        f.write(data)
    rows.append((name, len(data), len(set(data)), hashlib.sha256(data).hexdigest(), source, how))
    print(f"  {name}: {len(data):,} bytes, {len(set(data))} distinct byte values")


def pcm_of(wav):
    """The sample bytes of a RIFF/WAVE file (its 'data' chunk), and its 'fmt ' chunk."""
    assert wav[:4] == b"RIFF" and wav[8:12] == b"WAVE", "not a WAV file"
    pos, fmt, data = 12, None, None
    while pos + 8 <= len(wav):
        tag, n = wav[pos:pos + 4], struct.unpack("<I", wav[pos + 4:pos + 8])[0]
        body = wav[pos + 8:pos + 8 + n]
        if tag == b"fmt ":
            fmt = body
        elif tag == b"data":
            data = body
        pos += 8 + n + (n & 1)
    assert fmt is not None and data is not None, "WAV file without fmt or data"
    return fmt, data


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cit", help="path to cit-Patents.txt (SNAP); makes the four prefixes")
    args = ap.parse_args()
    os.makedirs(DL, exist_ok=True)
    rows = []

    if args.cit:
        print("prefixes of", os.path.basename(args.cit))
        with open(args.cit, "rb") as f:
            head = f.read(100_000_000)
        for label, n in (("100kb", 100_000), ("1mb", 1_000_000), ("10mb", 10_000_000), ("100mb", 100_000_000)):
            write(f"cit-{label}.txt", head[:n], "SNAP: https://snap.stanford.edu/data/cit-Patents.html",
                  f"the first {n:,} bytes of cit-Patents.txt", rows)

    print("generated")
    write("sweep-repetitive.txt", b"a" * SIZE, "generated", f"the letter a, {SIZE:,} times", rows)
    write("sweep-random.bin", random.Random(SEED).randbytes(SIZE), "generated",
          f"random.Random({SEED}).randbytes({SIZE}) in CPython {sys.version_info.major}.{sys.version_info.minor}", rows)

    print("Pizza&Chili corpus")
    for name, sub, out in (("dna.50MB.gz", "dna", "sweep-dna.txt"), ("english.50MB.gz", "nlang", "sweep-english.txt")):
        url = f"{PIZZA}/{sub}/{name}"
        with gzip.open(fetch(url, name), "rb") as f:
            write(out, f.read(SIZE), url, f"the first {SIZE:,} bytes after gunzip", rows)

    print("Open Speech Repository")
    fmt, pcm, used = None, b"", []
    for i in OSR_IDS:
        if len(pcm) >= SIZE:
            break
        try:
            f, d = pcm_of(open(fetch(OSR % i, "OSR_us_000_%04d_8k.wav" % i), "rb").read())
        except Exception as e:                       # a missing recording: skip it
            print(f"  skipped recording {i:04d}: {e}")
            continue
        assert fmt in (None, f), "recordings differ in format"
        fmt, pcm, used = f, pcm + d, used + [i]
    body = pcm[:SIZE - 44]
    assert len(fmt) == 16 and len(body) == SIZE - 44, "not enough audio for a 10 MB file"
    wav = b"RIFF" + struct.pack("<I", 36 + len(body)) + b"WAVEfmt " + struct.pack("<I", 16) + fmt + b"data" + struct.pack("<I", len(body)) + body
    write("sweep-audio.wav", wav, OSR % 0 + " (recordings " + ", ".join("%04d" % i for i in used) + ")",
          "the sample data of those recordings joined in that order under one 44-byte WAV header, cut to "
          f"{SIZE:,} bytes", rows)

    with open(os.path.join(HERE, "INPUTS.md"), "w") as f:
        f.write("# Input files\n\nBuilt by `scripts/make-inputs.py` on %s. The files live in `data/`, which git ignores.\n\n" % datetime.date.today())
        f.write("| file | bytes | distinct byte values | source | how it was made | sha256 |\n| --- | --- | --- | --- | --- | --- |\n")
        for name, n, a, sha, source, how in rows:
            f.write(f"| `{name}` | {n:,} | {a} | {source} | {how} | `{sha}` |\n")
    print("wrote INPUTS.md")


if __name__ == "__main__":
    main()
