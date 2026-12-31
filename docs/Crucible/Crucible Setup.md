# Crucible Setup

**Status: live lane on Halo** (owner pivot 2026-12-26: Crucible is the
standing Mistral-5-nano lane; the GUFO nemochonk stand is parked, retained
for comparison/rollback).

Crucible is the inference engine that serves NemoChonk-Nano-95B-A7B
(arch `nemochonk`) natively in MXFP4 on Halo (Fedora, Strix Halo gfx1151).
It has **no GGUF loader** — the engine-native checkpoint is the only target
(verified: zero `gguf` matches in `engine/`, recorded in Deployment
`docs/crucible/STATE.md`, 2026-12-25).

Live-facts sources (do not restate them here; link):

- Deployment `docs/STATE.md` — fleet-level lane facts.
- Deployment `docs/crucible/STATE.md` — lane-level live facts.
- Deployment `docs/findings/run-2026-12-27-halo-complete-gate.md` —
  registry-vs-reality probe.

## Install mechanic

The engine installs from a **release archive**, not a source build. The
mechanic is scripted in Deployment `scripts/crucible/setup_crucible.sh`
(runs on `fedora@halo`, idempotent — a re-run at the pinned tag is a no-op):

1. Premise checks: `~/git/bench/crucible.env` pin file present; engine
   absent or at a different version; disk floor under `$HOME`.
2. Download `install.sh` from the pinned tag as a **file** (repo rule: no
   `curl|bash`), syntax-check it with `bash -n`, then execute.
3. The installer verifies SHA-256 against `manifest.json`, installs server
   + plugins, and runs doctor. `--dir` keeps the location explicit
   (`~/crucible`).
4. Verify: the `VERSION` file matches the pinned tag. (The v0.58 launcher
   is a Python CLI with no top-level `--version`; the version surface is
   the `VERSION` file — measured on-host 2026-12-25.)

Private ROCm runtime is not passed by the script: Halo's system ROCm state
is a cutover-day check (`/opt/rocm/bin/rocminfo | grep -m1 gfx1151`); if it
fails, run `crucible setup --yes --model none --private-runtime yes`
afterwards and re-run the script.

The script installs the engine only. It never starts or stops a server and
never downloads model weights.

## Model fetch (native nemochonk checkpoint)

Fetch ownership (owner decision D7, 2026-12-30): **Deployment owns model
fetch mechanics.** The lane fetcher is Deployment
`scripts/crucible/fetch_crucible_nemochonk.sh` (Stage-5a, `fetch` and
`verify` modes):

- `hf download` of `mistralai/NemoChonk-Nano-95B-A7B-Preview` at a pinned
  revision — resumable and idempotent; rerun to resume.
- `verify` mode compares **bytes** against a measured table (4
  `consolidated-*.safetensors` shards + index + `params.json` +
  `tekken.json`), never existence.
- Disk-headroom floor before any multi-GB fetch.

The engine's own `pull` command also fetches the checkpoint and **bypasses
the fetcher** (confirmed by `setup_crucible.sh` comments). Benchmarking may
call Deployment to download models and keeps its fetch-verify assertions.

## Native nemochonk serving config

Current lane config (Deployment `docs/STATE.md`, renumbered 2026-12-28):

| Fact | Value | Source |
|---|---|---|
| Model | NemoChonk-Nano-95B-A7B, native MXFP4, vision + MTP built in (no mmproj/MTP sidecars) | Deployment `docs/crucible/STATE.md`, 2026-12-25 |
| Engine | crucible v0.58.0, installed at `~/crucible` | Deployment `docs/crucible/STATE.md`, 2026-12-25 |
| Context / streams | ctx 524288 / 4 streams / vision on | Deployment `docs/STATE.md`, 2026-12-28 |
| Engine port | `:8120` (moved from 8091 in the 2026-12-28 renumber) | Deployment `docs/STATE.md`, 2026-12-28 |
| Gateway | `http://100.111.18.23:8020/v1` (Tailscale bind; renumbered from 8000 on 2026-12-28); Tailscale front door `https://halo.tail7cafd.ts.net/nemochonk/v1` | Deployment `docs/STATE.md`, 2026-12-28 |
| Kiln dashboard | `:7000`, loopback-only (`ssh -L 7000:127.0.0.1:7000 fedora@halo`) | Deployment `docs/findings/run-2026-12-27-halo-complete-gate.md` (probe) and `docs/crucible/findings/run-2026-12-25-deploy-and-campaign.md` |
| Kiln events | `:8001` | Deployment `docs/findings/run-2026-12-27-halo-complete-gate.md` (probe, 2026-12-27) |

Port caveat: the 2026-12-27 registry-vs-reality probe recorded the engine
lane at `:8091` and the gateway at `:8000`; both were renumbered on
2026-12-28 (engine `:8120`, gateway `:8020`) per Deployment `docs/STATE.md`.
The probe predates the renumber — re-probe before quoting live ports.

The gateway has **no auth**; it is tailnet-only by design (owner decision
2026-12-26).

## Template-prefix cache caveat

Crucible prefix-caches the shared chat-template preamble (~13 tokens) even
for nonce-unique prompts, so `serving_bench.py --no-cache-prompt`'s
cache-hits refusal can never pass on this engine (verified 2026-12-25,
on-host probe; recorded in Deployment `docs/crucible/STATE.md`).

Consequences for bench runs:

- The campaign omits `--no-cache-prompt`; suite prompts stay nonce-unique.
- Reuse is template-only (<0.5% of suite prompt tokens).
- Any ingest of Crucible campaign artifacts must carry this note.

## Kiln companion (owner decision D3)

Kiln is Crucible's paired gateway/dashboard tool. Per owner decision D3
(2026-12-30) it is documented here as a companion section, not as a
standalone doc.

- **Form:** Python uv tool (local clone `C:\GIT\_LLM_Engines\crucible-kiln`,
  version 0.1.0, cloned 2026-12-25; upstream `jaedync/crucible-kiln`). It
  runs the engine as systemd user unit `kiln-crucible` and reads engine
  metrics from its journal.
- **Ports:** gateway 8000, dashboard 7000, live-events 8001, engine 8790 —
  all selectable at `kiln init` (verified: kiln `docs/QUICKSTART.md`,
  recorded in Deployment `docs/crucible/STATE.md`, 2026-12-25). The lane
  renumbered gateway 8000→8020 and engine 8091→8120 on 2026-12-28
  (Deployment `docs/STATE.md`).
- **Integration gap:** `kiln init` (v0.1.0) cannot validate a v0.58.0
  install — it requires the legacy Python-checkout layout (server/__main__.py,
  build/engine/crucible, EXL3 pack dir). The lane therefore hand-writes
  `kiln.toml` + the two user units (`setup_kiln.sh` replicates init's
  rendered schema). The v0.58 engine still emits the `crucible_*` journal
  lines kiln parses (doctor PASS, measured). The engine model comes from
  the catalog/HF cache — there is no `--pack` directory in this generation.
- **Open follow-ups:** Fleet Monitor registration of the kiln server;
  draft-acceptance metrics reconciliation (Deployment
  `docs/crucible/STATE.md`, recommended next actions).

## Bench results

Bench numbers are never restated here (family rule, 2026-12-29). They live
in AI_Tools_Benchmarking `docs/benchmarks/results/` and the bench DB. The
campaign run record is Deployment
`docs/crucible/findings/run-2026-12-25-deploy-and-campaign.md`.
