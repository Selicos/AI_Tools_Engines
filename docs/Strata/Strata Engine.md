# Strata Engine

**Status: retired lane, historical.** Owner decision D6 (2026-12-30) confirmed
this is a full engine doc, not a tombstone note.

Strata was the serving runtime on Forge (Fedora, RTX 5070 Ti) for
Qwen4-35B-A3B. It is no longer the fleet's Qwen4 lane; Basalt is the current
lane on Forge.

## Retirement evidence

Two dated, re-checkable records establish the retirement:

1. **Benchmarking QUICK_LAUNCH** (`AI_Tools_Benchmarking/docs/benchmarks/QUICK_LAUNCH.md`)
   records the lane as historical:

   > ### Qwen4 on Forge: Strata (retired lane, historical)
   >
   > Strata 0.2.30 (engine 0.1.79) was the serving runtime on Forge before the
   > 2026-12-15 card swap; Basalt v0.8.0 is the current lane.

2. **The 2026-12-27 probe** (`AI_Tools_Deployment/docs/findings/run-2026-12-27-halo-complete-gate.md`,
   read-only registry-vs-reality check) found Strata not running on Forge:

   > PASS        strata :8080  status=not-running, not listening

   A port-table entry is not proof of a service; the probe checked the host
   directly and found nothing listening on the registered port.

## No-live-claim rule

Do not describe Strata as a live Forge service without a current probe. Any
doc, dashboard, or registry entry that claims Strata is serving must cite a
probe dated after the claim was written. As of the 2026-12-27 probe, Strata
was not running on Forge.

## Historical facts (retired lane)

Recorded for history only; re-verify against a current probe before acting on
any of it.

- **Versions:** Strata 0.2.30 (engine 0.1.79).
- **Model store:** Qwen4-35B-A3B packs served from the 129 GB store at
  `~/models/models/qwen4-35b-a3b/` (QUICK_LAUNCH host table).
- **Packs:** `~/models/packs/` (2.2 GB, QUICK_LAUNCH host table).
- **Presets:** `~/.config/strata/launch-presets/`. These carry a plaintext API
  key — never commit them.
- **Registered port:** `:8080` on Forge (registry lane `strata`, status
  `not-running` as of the 2026-12-27 probe).

## Historical results

The bench lane, presets, and results are tracked in the Benchmarking repo:

- `docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md` §7
  (4070S matrix) and §4 (5070 Ti rows).
- `docs/benchmarks/results/Cross-Server-Report-2026-12-18.md` §2 (lane
  succession: Strata before the 2026-12-15 card swap, Basalt after).

## Current lane pointer

For the current Forge Qwen4 lane, see the Basalt docs in this repo
(`docs/Basalt/`) and Benchmarking `docs/benchmarks/QUICK_LAUNCH.md`.
