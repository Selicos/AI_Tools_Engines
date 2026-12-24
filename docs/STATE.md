# Project State — live facts

Updated 2026-12-23. This file holds the current facts. Plans under
docs/plans/ are build scaffolding; if a fact here conflicts with them, this
file is right.

## Numbers that are true right now

| Fact | Value |
| --- | --- |
| Repo skeleton | 2026-12-23 scaffold (Deployment-pattern, 16 files + 2 `.gitkeep`) |
| Engine docs copied | 17 files from AI_Tooling `docs/` at commit `4193ea9` |
| Excluded from copy | `Runtimes/Cross_Runtime_Benchmarks.md` — canonical in AI_Tools_Benchmarking `docs/benchmarks/supporting/` |
| Git state | `git init` done, **zero commits** — the human makes the first commit |

## Owner decisions (dated)

- **2026-12-23 — engine docs are copied, not moved.** AI_Tooling README,
  `docs/Wiki/`, and `scripts/Model_choice/*` link into the original folders;
  moves break them (verified by grep 2026-12-23).
- **2026-12-23 — repo scope is engine deployment/management docs**, same
  family skeleton as AI_Tools_Dashboard and AI_Tools_Deployment.

## Current artifacts

| Artifact | Produced by |
| --- | --- |
| `docs/MANIFEST.md` | scaffold, 2026-12-23 |
| `docs/<Engine>/` copies (17 files) | copy pass, 2026-12-23, source AI_Tooling `4193ea9` |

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

1. Human: first commit of the repo.
2. Human: decide when (if ever) AI_Tooling's engine doc originals get
   retired, and flip MANIFEST rows to mode=moved when that happens.
3. Flagged for Sean: `docs/Basalt/Forge-5070ti-Final-Results.md` and
   `docs/Basalt/Forge-5070ti-Strata-Basalt-Test-Prep.md` are bench-territory
   results copied here for engine-management context; AI_Tools_Benchmarking
   may want them or their supersession noted.
