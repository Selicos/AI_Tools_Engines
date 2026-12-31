# Basalt Run Index — Forge, Qwen4-35B-A3B NVFP4

One page per run directory. Derived from `sequence.log` tails and `rows.jsonl`,
not re-run. Built 2026-12-17 so a fresh session can answer "what did the
2026-12-16 runs show" from a file read instead of a transcript search.

## Notes and Tips

- Host: Forge (sean@forge), RTX 5070 Ti 16 GB (swapped 2026-12-15).
- Model pack: `~/models/basalt/Qwen4-35B-A3B-NVFP4.basalt` on Forge, kv int8,
  ple-io ram, port 8000.
- Run dirs are gitignored (`basalt-run-*` in `.gitignore`). They live in the
  repo root, not under `docs/`.
- Run-to-run noise on this card is ±5-6% (Final-Results doc). Use means,
  never single runs.
- Closing results and decisions: `Forge-5070ti-Final-Results.md` (2026-12-16,
  "the program's true first baseline"). Do not re-run to chase noise.

## Update 2026-12-30 — Forge engine is now v0.12.0

Basalt **v0.12.0** is installed and serving Qwen4-35B-A3B on Forge since the
2026-12-30 cutover at 01:57 MST. The live tree is `~/basalt`; `basalt.service`
is active and enabled, user linger is on, and `~/.local/bin/basalt-guard.sh`
launches `~/basalt/.venv/bin/python -m serve.server` with `~/basalt/bin/basalt`.
The served model id is `Qwen4-35B-A3B`; context 524288, 4 slots, KV int8, and
kv-pool 128k. (verified 2026-12-30; Forge `/v1/models`, `/health`, `/metrics`,
process cmdline, and systemd probe)

Release verified published 2026-12-30: tag `v0.12.0`, commit `09a63c2`.
Notable upstream deltas:

- LoRA adapters and control vectors beside the base model.
- Five control-vector flags removed (replaced by `--adapter`).
- Qwen4 ~7% faster decode (upstream claim; not a Forge A/B).
- Mistral 5 Nano crash fix.
- Qwen3.6-35B-A3B dropped from the default build.
- Config stays version 2.
- `--kv-disk` takes `--kv fp16`.
- `--kv-resident host` for Mistral 5 Nano/Glimmer.

## Update 2026-12-25 — v0.11.0 (superseded by v0.12.0)

Forge was upgraded v0.10.0 → **v0.11.0** on 2026-12-25 (sha256-gated
release-archive swap, owner cutover 13:09 MST; serve config unchanged: 4
slots / 512k / kv-pool 128k). The 2026-12-25 go-to A/B measured SWE top-10
wall −13% and 4k/16k ladder cells +1–11% at the same config; absolute
t/s across the v0.11.0 boundary is not comparable. Record:
AI_Tools_Deployment `docs/findings/run-2026-12-25-forge-basalt-v0.11.0.md`
(artifacts on Forge: `~/git/bench/results/newconfig-20261225-v010|v011/`).

## Update 2026-12-22 — superseded by the slots-matrix round

Basalt on Forge is now **v0.10.0** (measured 2026-12-22; the v0.8.0 runs below
are history, and the v0.10.0 think-block makes absolute decode non-comparable
across that boundary). The expanded slot × context matrix — slots 1-48,
contexts 32k-1m, prompt ladder, NIAH under load — is in
`AI_Tools_Benchmarking/docs/benchmarks/results/Forge-Basalt-Slots-Matrix-2026-12-22.md`.
Headline: no boot ceiling up to 48 slots (elastic KV); throughput plateaus at
~1,450 t/s at **8 slots (swarm knee, viable to 512k)**; 2 slots stays the
interactive default. Artifacts: Forge `~/bench-forge/slots-matrix-20261222/`.

## Update 2026-12-22 (evening) — new config of record

The Forge serve moved off the tuned-round config (2 slots, elastic-only KV):
**4 slots, 512k, `--kv-pool` floor (256k at the 22:55 cutover, revised to
128k later the same day — live serve keeps 256k until the next restart),
conversation cache 2 GiB RAM + 20 GiB disk**, deployed as the `basalt.service`
user unit via
`AI_Tools_Benchmarking/scripts/forge/deploy_basalt_serve.ps1`. Bench at
ladder parity + SWE top-10 at conc 4 (~425 t/s aggregate, both cache tiers
engaged): `AI_Tools_Benchmarking/docs/benchmarks/results/Forge-Basalt-
NewConfig-Bench-2026-12-22.md`. Pre-change backup on host:
`~/backups/basalt-serve-20261222-2253/`. Artifacts:
`~/bench-forge/newconfig-20261222/`.

## Runs (all 2026-12-15 evening Pacific, dir names carry the local date)

| Dir | Start | End | Rows | Hard failures | Shapes |
|---|---|---|---|---|---|
| `basalt-run-20261216-0540` | 21:40:38 | 21:44:08 | 6 | 0 | B-Q4-32k … B-Q4-256k |
| `basalt-run-20261216-0600` | 22:00:49 | 22:04:51 | 6 | 0 | B-Q4-32k … B-Q4-256k |
| `basalt-run-20261216-0608` | 22:08:40 | 22:12:50 | 6 | 0 | B-Q4-32k … B-Q4-256k |
| `basalt-run-20261216-0613` | 22:13:13 | 22:17:17 | 6 | 0 | B-Q4-32k … B-Q4-256k |

All four runs: same six shapes (32k, 64k, 96k, 128k, 192k, 256k context),
all `status: served`, zero hard failures. Each dir holds `rows.jsonl`,
`sequence.log`, and per-shape `serve.out` / `shapes.json` / `shapes-raw.jsonl`.

## Decode rates (t/s, from rows.jsonl)

| Shape | 0540 | 0600 | 0608 | 0613 |
|---|---|---|---|---|
| B-Q4-32k | 357.15 | 381.02 | 415.24 | 392.00 |
| B-Q4-64k | 364.48 | 379.34 | 342.21 | 305.25 |
| B-Q4-96k | 373.88 | 331.81 | 394.04 | 364.11 |
| B-Q4-128k | 406.31 | 318.45 | 394.44 | 322.74 |
| B-Q4-192k | 333.71 | 336.94 | 340.01 | 316.39 |
| B-Q4-256k | 354.26 | 338.71 | 358.21 | 334.76 |

Spread across the four runs at a fixed shape is within the ±5-6% noise band
the Final-Results doc records. No shape shows a systematic outlier.

## Where the detail lives

- Per-run raw data: `c:\GIT\AI_Tooling\basalt-run-<dir>\rows.jsonl`.
- Serve logs: `...\basalt-run-<dir>\<shape>\serve.out`.
- Closing analysis: `docs\Basalt\Forge-5070ti-Final-Results.md`.
- Prep doc: `docs\Basalt\Forge-5070ti-Strata-Basalt-Test-Prep.md`.
- Cross-server consolidation: `AI_Tools_Benchmarking\docs\benchmarks\results\Final-Cross-Server-Report-2026-12-16.md`.
