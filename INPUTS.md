# Input files

Built by `scripts/make-inputs.py` on 2026-12-05. The files live in `data/`, which git ignores.

| file | bytes | distinct byte values | source | how it was made | sha256 |
| --- | --- | --- | --- | --- | --- |
| `cit-100kb.txt` | 100,000 | 50 | SNAP: https://snap.stanford.edu/data/cit-Patents.html | the first 100,000 bytes of cit-Patents.txt | `cd1799c4508f353c634f23223fc57663b9b45877ef381701796269d8b4c34d13` |
| `cit-1mb.txt` | 1,000,000 | 50 | SNAP: https://snap.stanford.edu/data/cit-Patents.html | the first 1,000,000 bytes of cit-Patents.txt | `fbcfd8631a5807f263e8100fa43b5cc2d5cc50618c0cea7a70c98c901e6bdc40` |
| `cit-10mb.txt` | 10,000,000 | 50 | SNAP: https://snap.stanford.edu/data/cit-Patents.html | the first 10,000,000 bytes of cit-Patents.txt | `b7a3e13eeb74d96a73239343c0b5940550c5bf563746ecb163366b6c33be77cb` |
| `cit-100mb.txt` | 100,000,000 | 50 | SNAP: https://snap.stanford.edu/data/cit-Patents.html | the first 100,000,000 bytes of cit-Patents.txt | `310c9228872f948d357c25acf58b88b9745e8fe2993bdac1f1bb076abd0df738` |
| `sweep-repetitive.txt` | 10,000,000 | 1 | generated | the letter a, 10,000,000 times | `01f4a87c04b40af59aadc0e812293509709c9a8763a60b7f9e19303322f8b03c` |
| `sweep-random.bin` | 10,000,000 | 256 | generated | random.Random(20261205).randbytes(10000000) in CPython 3.14 | `ddca5b0070cb7de9008ca2f915507365d0946bf9c5edb72d8bade4a40db8bffb` |
| `sweep-dna.txt` | 10,000,000 | 6 | http://pizzachili.dcc.uchile.cl/texts/dna/dna.50MB.gz | the first 10,000,000 bytes after gunzip | `8130a7f94d2f4b068f28c8c2e90c2dfcb090c84ee5429826c615ba56baef4c38` |
| `sweep-english.txt` | 10,000,000 | 130 | http://pizzachili.dcc.uchile.cl/texts/nlang/english.50MB.gz | the first 10,000,000 bytes after gunzip | `ab426bd5952843c190cc9705f94dfe42a1fbbc53dcb06f480ebd21facea6d9f7` |
| `sweep-audio.wav` | 10,000,000 | 256 | http://www.voiptroubleshooter.com/open_speech/american/OSR_us_000_0000_8k.wav (recordings 0010, 0011, 0012, 0013, 0014, 0015, 0016, 0017, 0018, 0019, 0030, 0031, 0032, 0034, 0035, 0036, 0037) | the sample data of those recordings joined in that order under one 44-byte WAV header, cut to 10,000,000 bytes | `ee7470aa2d5d19f7011b4dea943c4d211f99e1ec423fd482da1f6ddcdc2795c5` |
