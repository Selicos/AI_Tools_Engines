# Project State — live facts

Updated 2026-12-30. This file holds the current facts. Plans under
docs/plans/ are build scaffolding; if a fact here conflicts with them, this
file is right.

## Numbers that are true right now

| Fact | Value |
| --- | --- |
| Repo skeleton | 2026-12-23 scaffold (Deployment-pattern, 16 files + 2 `.gitkeep`) |
| Engine docs copied | 17 files from AI_Tooling `docs/` at commit `4193ea9` |
| Excluded from copy | `Runtimes/Cross_Runtime_Benchmarks.md` — canonical in AI_Tools_Benchmarking `docs/benchmarks/supporting/` |
| Git state | Three commits exist; local `main` is ahead of origin by one commit (read-only `git log`, 2026-12-30). The human handles push. |
| Owned docs (this repo is the source) | `docs/Crucible/Crucible Setup.md`, `docs/Strata/Strata Engine.md`, `docs/findings/parity-review-2026-12-30.md` |

## Owner decisions (dated)

- **2026-12-23 — engine docs are copied, not moved.** AI_Tooling README,
  `docs/Wiki/`, and `scripts/Model_choice/*` link into the original folders;
  moves break them (verified by grep 2026-12-23).
- **2026-12-23 — repo scope is engine deployment/management docs**, same
  family skeleton as AI_Tools_Dashboard and AI_Tools_Deployment.

## Current artifacts

| Artifact | Produced by |
| --- | --- |
| `docs/MANIFEST.md` | scaffold, 2026-12-23; modes refreshed 2026-12-30 |
| `docs/<Engine>/` copies (17 files) | copy pass, 2026-12-23, source AI_Tooling `4193ea9` |
| `docs/Crucible/Crucible Setup.md` | card 2, 2026-12-30 (family cleanup plan) |
| `docs/Strata/Strata Engine.md` | card 4, 2026-12-30 (decision D6) |
| `docs/findings/parity-review-2026-12-30.md` | card 1, 2026-12-30 |

## Decisions recorded 2026-12-30 (family cleanup plan)

- **Parity review done:** 17 copies compared against AI_Tooling `4193ea9` —
  11 byte diffs (3 content, 8 line-ending-only). Engines is canonical for
  `docs/Basalt/Chat-Request-Hygiene.md` and `docs/Basalt/Run-Index.md`;
  AI_Tooling is canonical for the Halogen link rewrites. Record:
  `docs/findings/parity-review-2026-12-30.md`.
- **Strata is a retired lane** (decision D6): full engine doc at
  `docs/Strata/Strata Engine.md`; retirement evidence is Benchmarking
  QUICK_LAUNCH ("retired lane, historical") and the 2026-12-27 probe
  (not running on Forge).
- **Basalt v0.12.0 cutover completed** (decision D8): the live Forge tree and
  `basalt.service` were verified on 2026-12-30. Qwen4-35B-A3B is served by
  `~/basalt`; the guard launches that tree, the service is enabled, and linger
  is on. Recorded in `docs/Basalt/Run-Index.md` and
  `AI_Tools_Deployment/docs/findings/run-2026-12-30-forge-basalt-v0.12.0-cutover.md`.
  The v0.11.0/v0.12.0 benchmark pair remains non-comparable because
  `pool_workers=23` differs from 15.

## Open blockers — read before acting

1. AI_Tooling originals not retired — until Sean decides, every fix must
   land in both repos (MANIFEST drift rule).

## Fixed 2026-12-23 — do not re-fix

- The Halogen copy's `../Runtimes/...` link was rewritten to plain text
  pointing at AI_Tools_Benchmarking's canonical copy — this repo
  deliberately excludes `docs/Runtimes/`. Recorded in MANIFEST as an
  intentional copy-divergence from the AI_Tooling original.

## Explicitly dropped — do not reopen

- Copying `Cross_Runtime_Benchmarks.md` — three copies of one benchmark doc
  would rot on day one; Benchmarking owns it.

## Recommended next actions, in order

1. Human: push the one unpushed commit on local `main`.
2. Human: decide when (if ever) AI_Tooling's engine doc originals get
   retired, and flip MANIFEST rows to mode=moved when that happens.
3. Flagged for Sean: `docs/Basalt/Forge-5070ti-Final-Results.md` and
   `docs/Basalt/Forge-5070ti-Strata-Basalt-Test-Prep.md` are bench-territory
   results copied here for engine-management context; AI_Tools_Benchmarking
   may want them or their supersession noted.
