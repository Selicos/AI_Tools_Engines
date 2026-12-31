# AI_Tools_Engines

Engine deployment and management docs for Sean's local AI fleet: the setup
guides, run scripts, and operational notes for each inference engine and
runtime. This repo owns the **engine layer** — how each engine is installed,
configured, served, and managed on the hosts.

It is standalone: nothing here imports from another repo at runtime. It sits
alongside the other `AI_Tools_*` repos:

| Repo | Layer |
| --- | --- |
| `AI_Tooling` | Shared agent config, skills, and docs (the llm-tools library source lives in Generic-AI-Instructions) |
| `AI_Tools_Benchmarking` | Bench programs and results |
| `AI_Tools_Dashboard` | Monitoring: Grafana, Prometheus, exporters, fleet dashboard |
| `AI_Tools_Deployment` | Host deployment and maintenance |
| **`AI_Tools_Engines`** | **This repo:** per-engine setup and management docs |
| `AI_Tools_Utils` | Small tools and utility scripts |

## Status

**Content is COPIED, not moved.** As of 2026-12-23 the engine docs were
copied from `AI_Tooling/docs/` (originals stay there — live links in AI_Tooling
point at them). `docs/MANIFEST.md` records every copy's source and the drift
rule. Until Sean retires the AI_Tooling copies, a fix belongs in both repos.

## Engines covered

Lane status as of 2026-12-30 (sources: Deployment `docs/STATE.md`,
Benchmarking `docs/benchmarks/QUICK_LAUNCH.md`, the 2026-12-27 probe in
Deployment `docs/findings/run-2026-12-27-halo-complete-gate.md`). A port-table
entry is not proof of a live service; re-probe before quoting a live lane.

| Folder | Engine | Lane status |
| --- | --- | --- |
| `docs/Crucible/` | Crucible (native nemochonk serving) | **Active** — Halo (owner pivot 2026-12-26: standing Mistral-5-nano lane) |
| `docs/Basalt/` | Basalt (GUFO-family runtime; Forge and Bright targets) | **Active** — Forge; v0.12.0 is the owner-directed target, pending a separate owner-run upgrade (D8, 2026-12-30) |
| `docs/Halogen/` | Halogen | **Active** — Halo (Glimmer lane) |
| `docs/GUFO/` | GUFO | **Parked** — nemochonk stand retained for comparison/rollback |
| `docs/Strata/` | Strata | **Retired** — historical lane; not running per the 2026-12-27 probe |
| `docs/Lemonade/` | Lemonade (lemond) | Documented; no current lane claim |
| `docs/llama.cpp/` | llama.cpp direct | Documented; no current lane claim |
| `docs/VLLM/` | vLLM | Documented; no current lane claim |
| `docs/Model_Choice/` | Model selection reports and plans | Reference |
| `docs/Serving/` | Serving plans (boot automation et al.) | Reference |

Casing note: this repo's own script folders (when they exist) follow the
`scripts/Model_choice` spelling used in AI_Tooling, while the docs folder
keeps `Model_Choice` — each keeps its source's casing.

## Layout

| Path | What it is |
| --- | --- |
| `docs/STATE.md` | **Live facts. Read this first** — supersedes plans on conflict. |
| `docs/MANIFEST.md` | Every copied file → its AI_Tooling source. |
| `docs/plans/` | Master plans and task cards for engine work. |
| `docs/findings/` | Completion records and run logs. |
| `scripts/` | Engine helper scripts (Linux-bound: LF, called as `bash x.sh`). |
| `tools/` | Editing-host tooling. |
| `config/` | Non-secret example engine config. Real values stay on the host. |

## Rules that apply here

- Shell files are **LF**. `scp` from Windows clears the exec bit: call
  scripts as `bash script.sh`, never `./script.sh`.
- Engine docs quote speeds, versions, and flags as claims: name the command
  and the date, or mark them unverified.
- Bench numbers are AI_Tools_Benchmarking's domain: link, do not restate.
- Human runs all Git commands here; agents report the changed file list.
