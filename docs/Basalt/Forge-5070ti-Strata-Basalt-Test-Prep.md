# Forge 5070 Ti — Strata then Basalt Test Prep

Date: 2026-12-15. **Prep only — no benchmark runs were executed.**
All host facts below were read live from `sean@forge` on 2026-12-15.

> **Update 2026-12-16:** the runs described here were executed. Results and
> decisions are in `Forge-5070ti-Final-Results.md` (this folder) and in
> `AI_Tools_Benchmarking/docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md`.
>
> **Superseded 2026-12-19.** The hardware facts below are still true, but the
> results pointer above is stale: the 2026-12-16 report was superseded by
> `AI_Tools_Benchmarking/docs/benchmarks/results/Cross-Server-Report-2026-12-18.md`
> (report of record). Read that instead for current bands and decisions.

## 1. Hardware change (verified)

Forge's GPUs were swapped. The 4070 SUPER + 3060 pair is gone; Forge now has a
single **RTX 5070 Ti 16 GB** (Blackwell sm_120, NVFP4 capable):

```text
NVIDIA GeForce RTX 5070 Ti, driver 620.85.02, 16303 MiB, 33 MiB used, 36 C, 300 W
```

- RAM: ~62 GB total, ~60 GB available.
- Disk `/home`: 185 GB free (81% used).
- Driver supports CUDA 13; **no CUDA toolkit** in `/usr/local` (only needed to
  build Basalt from source — a release download avoids this).
- Port 8000 free; nothing serving on 8080 (Strata server down, as expected).

> Note: `docs/Benchmarks/Benchmark_Program_Findings_and_Modernization_Plan.md`
> and the fleet notes still describe Forge as 4070S+3060 and the 5070 Ti as the
> Windows box. That is now stale — the 5070 Ti is in Forge (Linux). Update the
> plan doc before publishing new baselines.

## 2. Strata state (verified)

- `strata 0.2.32 (build 0.1.82)` — upgraded since the 12-13 bench (0.2.30).
- `strata models list`: only **`qwen4-35b-a3b-ud-q4_k_xl` = present**.
  All others `missing_or_invalid`: `qwen4-35b-a3b-balanced`, `-compact`,
  `-ud-q8_k_xl`, `qwen36-ud-q4_k_xl`, `unsloth-ud-iq4_xs`.
- Model files on disk under `~/models/models/qwen4-35b-a3b/`:
  UD-Q4_K_XL shards, Q8_0 PLE, Q8_K_XL shards + `trunk40-UD-Q8_K_XL.gguf`,
  vision `.strata`, `mtp-rt/`, `expert-profile-40x256.bin`.
- Bench drivers in place: `~/run-strata-bench.sh` (suite) and `~/git/bench-basalt/`.
- Last suite `~/bench-forge/` (2026-12-14, 10 rows A1–D1, "failed: none") ran
  the **old 4070S/2xGPU topology** — rows named `-4070s` / `-2xgpu`. Those
  numbers are not comparable to a 5070 Ti single-card run.

## 3. Basalt state (verified)

`bash ~/git/bench-basalt/check_fedora_basalt_prereqs.sh` →
**READY: 0 fails, 3 warns**:

| Gate | Result |
| --- | --- |
| GPU 5070 Ti present, 16 GB, no compute process | ok |
| RAM ≥ 28 GB free for `--ple-io ram` | ok (60 GB) |
| Disk 184 GB free | ok |
| Port 8000 free | ok |
| `/usr/local/cuda-13*` | WARN — only needed to build from source |
| `BASALT_PACK` | WARN — pack not set / not on disk |
| `basalt` on PATH | WARN — not installed; `install_basalt_forge.sh` referenced but **does not exist** |

Missing for Basalt: the **engine binary** and the **NVFP4 pack**
(`Qwen4-35B-A3B-NVFP4.basalt`, ~34 GB — the copy on this workstation's `D:\LLM\Models\basalt\`
is that size). Bench driver `bench_basalt_qwen4.sh` is ready and defaults to the
32k–256k ladder, `--ple-io ram`, KV int8, port 8000.

## 4. Prep checklist — Strata first (no runs yet)

1. Re-measure the card: `strata` hardware/topology probe so the new 5070 Ti is
   recorded (old profiles all say `4070s`).
2. Re-register or re-fetch the missing models needed for the ladder
   (at minimum keep `qwen4-35b-a3b-ud-q4_k_xl`; decide whether q8_k_xl /
   compact / balanced are in scope now that the 2xGPU riser is gone).
3. Write new Strata launch profiles for single-5070 Ti (rename rows off
   `-4070s`/`-2xgpu`), context ladder 32k→256k, vision on/off as desired.
4. Bring up the Strata server (`strata` serve on :8080) and confirm
   `strata status` reaches it before any suite.
5. Dry-run `~/run-strata-bench.sh --list` (or equivalent) to confirm the row
   set; do not launch.

## 5. Prep checklist — Basalt second

1. Get the engine onto Forge: download the Linux **v0.8.0** release (no CUDA
   toolkit needed) and place `basalt` on PATH, or write the missing
   `install_basalt_forge.sh`.
2. Stage the pack: copy/`hf download` `Qwen4-35B-A3B-NVFP4.basalt` into
   `~/models/` (34 GB — fits in 185 GB free).
3. Set `BASALT_PACK=/home/sean/models/Qwen4-35B-A3B-NVFP4.basalt`.
4. Re-run `check_fedora_basalt_prereqs.sh` until 0 warns.
5. `BASALT_PACK=... bash bench_basalt_qwen4.sh --list`, then `--probe-only`
   (one load per rung) **only when a run is authorized** — stop at prep now.
6. Keep `max-context ≤ 262144` at KV int8 on the 16 GB card (use
   `basalt_config.reference.json`, not the old Windows config).

## 6. Order of operations (locked intent)

Strata ladder on the 5070 Ti first (extend the 12-14 matrix to the new card),
then Basalt NVFP4 reference on the same card. A single probe decode in the
community 5070 Ti band (~490–530 t/s at ctx 66661) is the sanity gate before a
full Basalt run.

## 7. Not done (out of scope this session)

- No serves launched, no benches run, no models downloaded.
- `environment-facts` / benchmark-plan docs still show the pre-swap hardware;
  flag for update.
