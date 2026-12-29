# Hardware-generated 8086 and 8088 test fixtures

These archives contain the original gzip-compressed MOO 1.2 files from Daniel Balsom's SingleStepTests. Each archive contains the 317 minimal core instruction files and the 17 supplemental files from the same pinned revision. The supplemental files include directed large-count shifts, decimal adjustment, and multiplication/division edge cases.

| CPU | Upstream revision | Cases | Archive SHA-256 |
|---|---|---:|---|
| 8086 | [v2, b5cf1e3](https://github.com/SingleStepTests/8086/tree/b5cf1e37482db4f185964bca7804ef3c9d7a4c1f/v2) | 13,270 | 6086BDF4C2FC655EA09D24A79EBB0B447DA4FF7B9B16FE81BB731A90A7C40AA3 |
| 8088 | [v3, d9d99b7](https://github.com/SingleStepTests/8088/tree/d9d99b76bad5457042fff1ac946c03901f2dc045/v3) | 13,270 | 579254D5D096CFD1094D71F308D9A5837702CFEF2EC22DAA967755312460D888 |

The original MIT license notices are included alongside the fixtures. The X# test reader compares the complete architectural register and memory results, per-case register masks and captured I/O transactions. Timing traces and instruction prefetch state are outside the functional CPU model.

Run `tests/Verify-Cpu.ps1 -Download -Full` for the pinned full core and supplemental datasets. The downloader validates each compressed file against the upstream Git blob hash and stores the large datasets under the ignored `legacy/cpu-tests` directory.
