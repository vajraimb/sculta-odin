# sculta-odin

Full Odin port of [Sculta Rattle](https://github.com/ShuaixinHuang/sculta-rattle) (Rust rewrite of the 3D modeling CLI Sculta / Forma), with byte-for-byte CLI parity verification and apples-to-apples speed benchmarks against the Rust implementation.

- Reference article: https://mp.weixin.qq.com/s/uEOVfMO390sPuULDVbcenA ("scult" = Sculta / Sculta Rattle)
- Upstream Rust port: `ShuaixinHuang/sculta-rattle` (`56aed65`)
- Original Forma `make_box` baseline: `ShuaixinHuang/forma` (`bbd1023`), `wrong-nebula/sculta`

## Repository Layout

- `odin-cli/sculta.odin` — Complete Odin CLI port (`box`, `frustum`, `cyl`, `cone`, `pipe`, `sphere`, `torus`, `revolve`, `extrude`, `sweep`)
- `kbench/` — Reconstructed Rust box-kernel benchmark (`forma` `make_box` vs. Sculta Rattle array kernel)
- `kbench-odin/kbench.odin` — Equivalent Odin kernel benchmark
- `difftest.py` — 706-case random & edge-case differential test (`stdout`, `stderr`, exit code) against `rustc` build
- `run_kbench.py`, `run_cli.py` — Benchmark drivers
- `results-kbench.csv`, `results-kbench-varied.csv`, `results-cli.csv` — Raw timing data

## Equivalence Verification

- Upstream `tests/geometry.py`: **8/8 passed**
- Upstream `tests/compare_cli.py`: **11/11 byte-for-byte identical** to `rustc` build
- `difftest.py`: **706/706 cases** with 0 mismatches across `stdout`, `stderr`, and exit code

## Benchmark Summary

Same machine, 1 warmup run + 10 timed runs (median). Note that the original article's 28.1× box-kernel harness is not published in the upstream repo, so `kbench` reconstructs the documented method from the README and Forma `make_box` source (original article reported 7,986,056 bytes vs. 9,176,685 bytes here; compare relative speeds across builds on the same machine).

| Benchmark | Original Forma | Sculta Rattle (Rust) | Odin |
|---|---:|---:|---:|
| 500k boxes (fixed dimensions) | 169.8 ms | 3.47 ms | **3.30 ms** (`-o:speed`) |
| 500k boxes (varied dimensions) | 178.6 ms | 7.85 ms | **7.05 ms** |
| In-memory OBJ formatting (30k records) | 77.3 ms | 66.2 ms | **50.2 ms** (`-o:aggressive`) |
| Disk OBJ write (30k records) | 83.8 ms | 73.0 ms | **48.4 ms** (`-o:aggressive`) |

- **Box generation kernel**: Odin ≈ Rust (**0.95–1.11×**)
- **OBJ formatting & disk write**: Odin is **1.2–1.7× faster** than Rust
- **CLI end-to-end (large meshes)**: Odin is **1.7–2.0× faster** (e.g., 190 MB torus: Rust `832 ms` vs. Odin `420 ms`)

## Build Commands

```bash
# Odin CLI
cd odin-cli && odin build . -o:speed -out:sculta-odin-speed
# or -o:aggressive

# Odin kernel benchmark
cd kbench-odin && odin build . -o:speed -out:kbench-odin-speed

# Rust kernel benchmark (opt-level = 2, matching upstream rustc -O)
cd kbench && cargo build --release
```
