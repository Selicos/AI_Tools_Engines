# Model Setup Report — Work Plan

Plan file for [Model_Setup_Report.md](Model_Setup_Report.md). Track progress here.
Update the status column as each phase lands. Do not put progress notes in the
report itself.

## Standing rules for this work

- Docs are the deliverable. Write the section first, then the script it describes.
- STE-flavoured prose. Short active sentences, no semicolons, bare code fences.
- Every number carries its conditions (build, flags, concurrency, date).
- Label every claim: **measured**, **verified-in-source**, **assumed**, **untested**.
- No status tags in the doc. Sean adds those.
- Consolidate at each phase boundary. One fact, one place. Cross-reference instead
  of repeating.
- Nothing goes into the report that is not traceable to a source read this session
  or a measurement on the host.

## Decisions taken (do not re-open without a new fact)

| # | Decision | Basis |
| --- | --- | --- |
| D1 | Option B (Lemonade fronts native GUFO over the `cloud` proxy) is the recommended target | GUFO relay forwards the body verbatim; keeps the nix build and the measured flags; no duplicate 115 GiB download |
| D2 | Option A (Lemonade owns GUFO through the `gufo:rocm` container recipe) is documented as the alternative | Registry has `Qwen3.8-Flash-Next-Gufo` and `Qwen3.8-27B-Gufo`; costs a second weight copy and a version Sean does not control |
| D3 | The 3060 box runs its own `lemond` with native `llamacpp cuda` | sm_86 is a core-tier CUDA target |
| D4 | The Halo `lemond` registers the 3060 `lemond` as a second `cloud` provider | Gives one client-facing endpoint across two machines |
| D5 | Codex CLI must reach GUFO directly, not through the proxy | `CloudServer::responses()` returns UnsupportedOperationException |
| D6 | Claude Code big/small split needs manual env overrides | `lemonade launch claude` sets OPUS/SONNET/HAIKU/SUBAGENT to one model |
| D7 | FN at `--sessions 1` does not scale concurrency | Measured 2026-12-03: C2/C4 warn "exceeded logical capacity 1" |
| D8 | YaRN is not available for the 27B | No YaRN in the qwen family; native context is already 262144 |

## Open questions

| # | Question | Blocks |
| --- | --- | --- |
| Q1 | Proxy overhead through `lemond` vs direct GUFO — how many ms and what % of decode? | Phase 5 measurement; §6 recommendation strength |
| Q2 | Does Lemonade `cloud` discovery accept GUFO's exact `/v1/models` schema? | Phase 5 smoke test |
| Q3 | Which Strix Halo box does Sean have — any internal PCIe slot? | §9 hardware growth only; not blocking |
| Q4 | Does Sean want the 3060 to also host embed+rerank, or keep those on the Halo NPU? | §7 role table has both; recommendation picks 3060 |
| Q5 | Is `lemond` on the 3060 box already installed, or is that a fresh install? | Phase 6 script scope |

## Phases

| Ph | Work | Output | Status |
| ---- | --- | --- | --- |
| 0 | Plan file, evidence index, decisions log | this file | done |
| 1 | Skeleton: exec summary, TOC, glossary, current-state baseline | Report §1–§3 | done |
| 2 | Role model and the model index (per Continue role + agent jobs) | Report §4 | done |
| 3 | Runtime and routing layer: GUFO limits, Lemonade features, Option A/B, router | Report §5–§6 | done |
| 4 | Client wiring: Continue, Copilot, Claude Code, Pi, Codex | Report §7 | done |
| 5 | Verification plan + measured data tables + consolidation pass | Report §8, §10 | done |
| 6 | Scripts in `scripts/Model_choice/` + config samples | scripts + §11 | done |
| 7 | Final read: duplication, broken links, claim labels, "My setup" | Report complete | done |
| 8 | Expert reviews (architect + local-llm), verify findings vs source, apply | Report + scripts revised | done |

## Consolidation findings (Phase 7, 2026-12-03)

- Registry audit against `server_models.json` corrected three claims:
  EmbeddingGemma is NOT in Lemonade's registry (GUFO/halogen only);
  Qwen2.5-Coder-1.5B exists only as AMD Hybrid/NPU recipes (CUDA needs
  self-register); nomic is v1/v2-moe, not v1.5.
- Router policy rewritten to the real `collection.router` schema
  (`docs/dev/router-policy.md`) — the first draft used an invented shape.
- Cloud discovery verified in source: `is_chat_model()` falls back to
  `infer_type(id)` for bare /v1/models; FN passes. `completion()` IS relayed
  (only responses/embed/etc are not).
- §8 step refs, model-id placeholders, and diagram/role-table agreement
  checked across §1/§4/§6/§7/§8/§11.
- Scripts deployed to ~/git/bench/ and `bash -n` clean on target; JSON/YAML
  validated locally.

## Review findings applied (Phase 8, 2026-12-03)

Two expert reviews run per the directive; every finding checked against source
before applying. 25 findings total, 2 blockers each round:

- **BLOCKER (llm)**: `cloud` relay with an API key over plain http is blocked
  outright (`cloud_server.cpp` `resolve_creds`) — all `cloud install` commands
  now carry `--allow-insecure-http` (flag verified at `main.cpp:1618`).
- **BLOCKER (both)**: Gemma + autocomplete are both LLM-type; at the default
  `max_loaded_models: 1` they evict each other. `setup_3060.sh` sets
  `max_loaded_models 2` and `ctx_size 16384` (default `ctx_size: -1`
  auto-sizes to the whole card).
- **MAJOR (llm)**: GUFO `--context` is per-session (`docs/internal/server.md`),
  so sessions 4 at 262144 cannot start on 128 GB — `fn_sessions_test.sh`
  tests at 32768 and restores production at 262144/sessions 1.
- **MAJOR (arch)**: Option A does NOT remove the lemond hop — §6.2 rationale
  rewritten; §8 fail path is client-side direct retarget, not Option A.
- **MAJOR (arch)**: new §12 — SPOF table (lemond/GUFO/3060/LAN failures, what
  survives) and stated security posture (no LAN auth; firewall commands).
- **MAJOR (llm)**: short-no-tools rule rationale reframed (TTFT, not decode);
  registry sizes corrected (5.97/0.64/0.636 GB ≈ 8.4 GB total on the 3060).
- Applied MINORs/NITs: Anthropic relay is lossy (`thinking` only, no
  count_tokens) → §7.3 + §8 step 5; "verbatim" overstated (model rewrite +
  `max_tokens` alias + injected `include_usage`) → §1/§6.1; edit role
  double-owned → Gemma `roles: []`; NPU weight-duplication gate → §9 item 1;
  ADR status line; placeholder unified to `REPLACE_FN_ID`.
- Q1 (relay overhead) and Q2 (discovery schema) stay open pending §8 runs;
  Q3–Q5 answered by the design (Halo box = fedora-llm; embed/rerank on 3060;
  3060 install scripted in `setup_3060.sh`).

## Section map (target)

1. Executive summary — the decision, the gain, the cost, the risk
2. Table of contents
3. Where things stand today — GUFO FN on 7777, LM Studio on the desktop, one model
   per need, manual swap
4. The role model — what jobs actually run, which model should own each
5. Runtime inventory and limits — GUFO, Lemonade, halogen, llama.cpp, what each
   can and cannot do
6. Target architecture — Option A, Option B, the router, two machines as one endpoint
7. Client wiring — Continue roles, VS Code Copilot, Claude Code, Pi, Codex
8. Verification — what is measured, what is assumed, what must be tested
9. Growth path — second 3060, NPU, new model releases
10. Measured data — the bench tables with conditions
11. Scripts and sample configs — the deploy bundle

## Evidence index (sources read this session)

- `c:\GIT\lemonade\src\cpp\server\backends\cloud\cloud_server.cpp` — relay forwards
  body verbatim, rewrites only `model`; `responses()` unsupported; chat-only scope
- `c:\GIT\lemonade\src\cpp\include\lemon\backends\cloud\cloud_server.h` — scope
  comment: embeddings/audio/reranking/image intentionally not served
- `c:\GIT\lemonade\src\cpp\cli\agent_launcher.cpp:116-126` — Claude Code env vars,
  one model for OPUS/SONNET/HAIKU/SUBAGENT
- `c:\GIT\lemonade\src\cpp\resources\server_models.json:3207-3260` — `gufo` and
  `halogen` recipe entries with exact checkpoint names
- `c:\GIT\lemonade\docs\dev\backends-reference.md:45` — `gufo | rocm | guest |
  container | linux | amd_gpu (gfx1151)`
- `c:\GIT\lemonade\docs\guide\configuration\container-backends.md` — container
  setup, Podman/crun/render, SELinux `container_use_devices`
- `c:\GIT\lemonade\docs\guide\configuration\multi-model.md` — per-type LRU pools,
  `max_loaded_models`, routing-helper pool, NPU exclusivity
- `c:\GIT\lemonade\docs\api\router.md`, `docs\dev\router-policy.md` — conditions,
  registration, `/v1/routing/validate`
- `c:\GIT\lemonade\docs\api\lemonade.md` — health, stats, system-stats, downloads,
  classify, logs stream
- `c:\GIT\gufo\docs\server.md` + `src/cli/serve/http_server.cpp` — full route table;
  rerank is a 501 stub; `/metrics` exists
- `c:\GIT\gufo\docs\cli.md`, `docs/internal/server.md` — one model per process;
  llama-swap for several
- `c:\GIT\gufo\docs\models\README.md` — install IDs; EmbeddingGemma 2 is the only
  Gemma family
- `c:\GIT\gufo\docs\models\embeddinggemma-2.md` — `serve embedding --npu`
- `c:\GIT\halogen-flash-server\docs\NPU.md` — NPU model list, fabric clock hold,
  memory costs, TheRock#8709
- Continue docs (docs.continue.dev, checked 2026-12-03) — six roles: chat,
  autocomplete, edit, apply, embed, rerank; per-role recommendations
- Host measurements: `~/git/bench/qwen27-matrix-2026-12-02/`,
  `~/git/bench/fn-suite-2026-12-03/`, `~/git/bench/ctx-probe-2026-12-02/`
