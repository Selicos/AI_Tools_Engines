# Multi-Model Home Setup: GUFO, Lemonade, and a Second GPU

Author: Sean (with Copilot research) · Last modified: 2026-12-03

**Status: proposed.** The §8 gates have not run. Accepted triggers: §8 steps
1–2 pass and step 3 shows autocomplete TTFT under ~150 ms over LAN. Revisit
triggers: §6.2's last paragraph, §9, and any §8 step failing its stated bar.

A thesis on the current single-engine LLM setup on fedora-llm and the desktop,
and the concrete path to a routed multi-model setup across the Strix Halo and an
RTX 3060 box. Work plan and evidence index: [PLAN.md](PLAN.md).

## Notes and Tips

- Model ids written as `gufo.REPLACE_FN_ID` are placeholders. The `nvidia.`
  names are the same class of guess — both sides come from
  `GET :13305/v1/models` after `cloud install` (§8 step 1). `setup_fleet.sh`
  refuses to register a policy that still contains `REPLACE_FN_ID`.
- `fedora-gpu2` is a placeholder hostname for the 3060 box. Set the real name
  in `setup_fleet.sh` before first run.
- Codex CLI must always talk to GUFO on 7777 directly. The Lemonade relay
  cannot serve its wire (§7.5).
- Never `kill -9` a GUFO server. It leaks GTT. Use SIGTERM (§11).
- The Lemonade router is marked *experimental* upstream. The deterministic
  conditions used here are evaluated locally and are the low-risk part.
- Every number in this report carries its date and conditions. §10.5 lists
  what is assumed rather than measured.

## 1. Executive summary

**Keep GUFO as the engine. Add Lemonade as the control plane.**

GUFO serving Qwen3.8-Flash-Next (FN) is the fastest and the only byte-stable
runtime measured on the Halo. In the coding-suite matrix of 2026-12-02, GUFO
serving Qwen3.8-27B beat Lemonade serving the same weights on every cell:
decode 1.41x, prefill 1.42x, and 2.3x aggregate output at concurrency 4.
GUFO held byte-identical greedy output on 8 of 8 cases across 3 reps.
Lemonade's llama.cpp backend varied on 6 of 8. See §10 for the tables.
So the plan does not move serving away from GUFO. It puts Lemonade in front of
GUFO as a router, registry, and launcher, and adds the 3060 box as a second
`lemond` for small-model work.

**The target setup in one paragraph.** GUFO keeps serving FN on port 7777 with
the flags in [GUFO Setup Fedora.md](../GUFO/GUFO%20Setup%20Fedora.md), unchanged.
The `lemond` already running on the Halo registers GUFO as a `cloud` provider
(chat-only relay, passes the request body through with only a model-name rewrite
and two known additions — §6.1) and registers the 3060 box's
`lemond` as a second `cloud` provider. A router policy on the Halo `lemond`
picks big model versus small model per request. Every client — Continue, VS Code
Copilot, Claude Code, Pi — points at one endpoint: `http://fedora-llm:13305`.
The 3060 runs autocomplete, embeddings, reranking, and cheap utility work on
CUDA models, off the Halo entirely.

**What you gain.** One client-facing endpoint across two machines. Prometheus
metrics, `/v1/health`, `/v1/stats`, and the log stream for everything, including
the proxied GUFO traffic. `lemonade launch claude|pi|codex|opencode` starts the
agent harnesses wired to the fleet. Model registry and pull for the small
models. Keyword and semantic routing between models without touching clients.

**What it costs.** The `cloud` relay is chat-only: no embeddings, reranking, or
audio through the proxy, and `POST /v1/responses` returns
UnsupportedOperationException, so Codex CLI must keep talking to GUFO directly
on 7777. Relay overhead is real but unmeasured — the first verification step in
§8 measures it with the existing bench harness. Option A (Lemonade owns GUFO in
its container recipe) is documented in §6 but rejected: it duplicates 115 GiB of
weights and pins the GUFO build to the container image, not to the nix build.

**Known gaps to plan around.**

| Gap | Workaround |
| --- | --- |
| Codex CLI needs `/v1/responses`; the cloud relay does not serve it | Point Codex at GUFO `http://fedora-llm:7777` directly |
| Embeddings and rerank are outside the cloud relay's scope | Serve them on the 3060 `lemond` natively, or a second GUFO `serve embedding` process on the Halo |
| `lemonade launch claude` sets Opus, Sonnet, Haiku, and subagent models all to one model | Export `ANTHROPIC_DEFAULT_HAIKU_MODEL` and `CLAUDE_CODE_SUBAGENT_MODEL` after launch to split big/small |
| FN currently serves with `--sessions 1` and does not scale concurrency | Measured 2026-12-03: C2 and C4 exceed the reported logical capacity 1. Raise `--sessions` when the router sends more than one stream to FN |

## 2. Table of contents

1. [Executive summary](#1-executive-summary)
2. [Table of contents](#2-table-of-contents)
3. [Notes and Tips](#notes-and-tips)
4. [Where things stand today](#3-where-things-stand-today)
5. [The role model: which job needs which model](#4-the-role-model-which-job-needs-which-model)
6. [Runtime inventory and limits](#5-runtime-inventory-and-limits)
7. [Target architecture](#6-target-architecture)
8. [Client wiring](#7-client-wiring)
9. [Verification plan](#8-verification-plan)
10. [Growth path](#9-growth-path)
11. [Measured data](#10-measured-data)
12. [Scripts and sample configs](#11-scripts-and-sample-configs)
13. [Failure modes and security](#12-failure-modes-and-security)

## 3. Where things stand today

Three serving stacks run today with no connection between them.

```mermaid
graph LR
  subgraph Desktop["Desktop PC (RTX 4070 Super)"]
    LMS["LM Studio lms<br/>port 1234<br/>3 models loaded"]
    CONT["Continue<br/>(VS Code)"]
    CONT -->|"all roles"| LMS
  end
  subgraph Halo["fedora-llm (Strix Halo, 128 GB)"]
    GUFO["GUFO serve llm<br/>port 7777<br/>Qwen3.8-Flash-Next"]
    LEM["lemond :13305<br/>Qwen3.8-27B-GGUF loaded<br/>no clients wired"]
  end
  CHAT["Chat here<br/>(Copilot)"] --> GUFO
```

**Serving state, verified on the host 2026-12-02/03.**

- GUFO dev build `9ed257a` serves FN on 7777: UD-Q4_K_XL + MTP-shared-Q8_0
  draft + mmproj-BF16, `--context 262144 --think on --reasoning-effort high
  --reasoning-budget 4096`, no `--sessions` flag, so one session. The full
  command and the memory arithmetic live in
  [GUFO Setup Fedora.md](../GUFO/GUFO%20Setup%20Fedora.md).
- Qwen3.8-27B is installed under `~/.local/share/gufo/models/qwen27-q4/`
  (Q4_K_XL + DFlash2 draft + mmproj). It cannot run beside FN; swapping the two
  is a manual stop-and-start. At full context the 27B probe took 33516 MiB of
  the GPU with sessions=1 (2026-12-02).
- `lemond` runs on the Halo (installed at `/opt/bin/lemond`) with
  Qwen3.8-27B-GGUF loaded through the llama.cpp recipe. Nothing routes to it.
  Its decode on the 27B is 1.41x slower than GUFO's (§10.2) and its greedy
  output is not byte-stable.
- LM Studio on the desktop loads three models at boot (`lms.service`): Gemma 4
  e4B, Qwen 3.6 35B A3B, Qwen 3.8 27B.
- Continue (`docs/Continue/config.yaml`) points every model and every role at
  LM Studio `127.0.0.1:1234/v1`. The 27B entry carries the `embed` and `rerank`
  roles, which Continue's own docs discourage — a chat model scores worse than a
  purpose-built embedding or rerank model.

**The measured numbers that frame the decision** (conditions in §10):

| Fact | Value | Label |
| --- | --- | --- |
| FN decode, C1, coding-suite-v1 | 52.25 tok/s, draft acceptance 65% | measured 2026-12-03 |
| FN prefill | 1262 tok/s | measured 2026-12-03 |
| FN output tok/s at C2 and C4 | 49.5 and 49.4 — flat | measured; sessions=1 serialization |
| 27B on GUFO vs Lemonade, C1 decode | 33.2 vs 23.6 tok/s | measured 2026-12-02 |
| 27B greedy stability | GUFO 8/8 byte-stable; Lemonade 6/8 varied | measured 2026-12-02 |
| 27B native context | 262144; YaRN does not apply to this family | verified in GGUF + source |

**What hurts today.**

- Two engines, two hosts, no shared view. No single place shows what is loaded,
  how busy it is, or where a request went.
- No routing. Every client picks a model by hand, and the pick is per-client.
- The desktop and the Halo cannot help each other. The 3060 box runs nothing.
- Small utility work (summaries, rename suggestions, doc-maintenance passes,
  guard/classifier calls) goes through the same big model as deep work, on
  whichever box that client happens to reach.
- Multi-model agent work — a big model that thinks plus a cheap model that
  scrubs — has no home. Neither LM Studio nor a bare GUFO process routes it.

## 4. The role model: which job needs which model

A model choice is a role assignment. The roles below come from three places:
Continue's model roles (chat, autocomplete, edit, apply, embed, rerank —
docs.continue.dev, checked 2026-12-03), the agent harnesses you run (Claude
Code, Pi, Codex each have a main model plus auxiliary calls), and the work you
actually do in this workspace (long reasoning over a repo, doc maintenance,
bench analysis, code edits).

```mermaid
graph TD
  subgraph Big["Deep work — Halo GPU (GUFO)"]
    FN["Qwen3.8-Flash-Next<br/>agent chat, reasoning, code-gen<br/>262k context, MTP draft"]
    B27["Qwen3.8-27B<br/>alt primary, tool-use heavy<br/>DFlash2 draft, sessions 4"]
  end
  subgraph Small["Utility work — 3060 box (lemond/llamacpp)"]
    A4["Gemma-4-E4B or Qwen3.5-4B<br/>summaries, doc passes,<br/>Claude-Code Haiku role"]
    AC["Qwen2.5-Coder-1.5B<br/>autocomplete"]
    EM["Qwen3-Embedding-0.6B<br/>embeddings"]
    RR["bge-reranker-v2-m3<br/>reranking"]
  end
  subgraph NPU["Guard work — Halo NPU (halogen, opt-in)"]
    G["qwen3guard 0.6b, decider 0.8b<br/>moderation, routing hints"]
  end
  REQ["One endpoint<br/>lemond :13305 router"] -->|deep| FN
  REQ -->|alt primary| B27
  REQ -->|cheap/utility| A4
  CLI["Client role endpoints<br/>(Continue embed/rerank/autocomplete)"] -.->|bypass the proxy| AC
  CLI -.-> EM
  CLI -.-> RR
```

### 4.1 Role assignments

Preference order honored: Google/Gemma first where a Gemma model is genuinely
competitive for the role, then Qwen 3.5/3.8, then the efficient specialist.

| Role | Pick | Runs on | Why this one | Alternative |
| --- | --- | --- | --- | --- |
| Agent chat / reasoning (primary) | **Qwen3.8-Flash-Next** Q4_K_XL + MTP | Halo, GUFO :7777 | Fastest measured decode (52 t/s) and prefill (1262 t/s), 262k context, byte-stable greedy | Qwen3.8-27B + DFlash2 when tool-use quality beats speed (§10.1 shows FN ahead on acceptance too: 65% vs 52%) |
| Agent chat (secondary box) | **Qwen3.8-27B** Q4_K_XL | Halo, GUFO (swap) or 3060 at Q2/Q3 quality loss | Same family, better raw quality per token on some code tasks | Keep FN primary; 27B is the fallback when FN misbehaves |
| Cheap utility chat (Haiku role, summaries, doc-maintenance passes) | **Gemma-4-E4B** | 3060 `lemond`, llamacpp cuda | Your Gemma preference; E4B is the strongest small Google model in the Lemonade registry; 12 GB fits Q4 comfortably | Qwen3.5-4B-GGUF (registry) — faster, slightly weaker prose |
| Autocomplete | **Qwen2.5-Coder-1.5B** (GGUF, self-registered) | 3060 `lemond` as a `user.*` model, or a bare llama-server | Small, latency-critical role: the target is sub-100 ms *time-to-first-token*; a full 16–32 token completion lands 200–500 ms on a 3060 (~60–90 tok/s decode) plus 1–3 ms LAN. 1.5B Q4 uses ~1.2 GB. **Registry gap**: Lemonade ships this size only as AMD Hybrid/NPU recipes (`server_models.json:361,696`), so on CUDA it comes in via `lemonade pull` with local-checkpoint flags or a side llama-server | Qwen3-0.6B-GGUF (registry) as a smaller fill |
| Embeddings | **Qwen3-Embedding-0.6B** | 3060 `lemond` | In the Lemonade registry (`Qwen3-Embedding-0.6B-GGUF`), native embed recipe on CUDA | nomic-embed-text-v1-GGUF (registry); **EmbeddingGemma** is *not* in Lemonade's registry — it lives on the GUFO side (`embeddinggemma-2` install ID, NPU-capable) or halogen |
| Reranking | **bge-reranker-v2-m3** | 3060 `lemond` | Specialist cross-encoder; Continue docs explicitly warn against chat-model rerank (your current config does that) | qwen3-reranker-0.6b on the Halo NPU via halogen |
| Guard / moderation | **qwen3guard-gen-0.6b** | Halo NPU via halogen `HALOGEN_NPU_MODELS` | One forward pass per request on silicon that idles today | Skip until halogen NPU host setup is done |
| Classifier / decider | **decider-0.8b** (halogen) or Qwen3-0.6B (3060) | NPU or 3060 | Router-policy classifier conditions (§6.3, §9) can call it | Keyword rules need no model at all — start there |
| Vision input | FN's mmproj-BF16 | Halo, already loaded | FN serves images today with the mmproj in the running command | — |
| ASR / TTS | qwen3-asr / qwen3-tts | Halo NPU (GUFO `serve asr/tts --npu`) or 3060 | Off the GPU either way | whisper.cpp via lemond on the 3060 |

### 4.2 Model index

What exists to fill those roles, by source. **Registry** = `lemonade` model
names you can pull today. **GUFO** = `gufo model install` IDs. **halogen NPU** =
`HALOGEN_NPU_MODELS` values.

| Model | Size on disk | Source | Host fit | Role |
| --- | --- | --- | --- | --- |
| Qwen3.8-Flash-Next-Gufo | 115.0 GB | Lemonade registry (container) / GUFO local | Halo only | primary chat |
| Qwen3.8-27B-Gufo | 19.6 GB | Lemonade registry (container) / GUFO local | Halo; 3060 only heavily quantized | alt primary |
| Gemma-4-E4B-it-GGUF | 5.97 GB Q4_K_M (registry) | Lemonade registry | 3060 (fits with room) | utility chat |
| Qwen3.5-4B-GGUF / -MTP-GGUF | 3.58 / 3.66 GB Q4 (registry) | Lemonade registry | 3060 | utility chat; the MTP variant adds a draft head llama.cpp can use — the faster pick if throughput beats the Gemma preference |
| Qwen3-4B / 1.7B / 0.6B-GGUF | 0.4–8 GB | Lemonade registry | 3060 | classifier, cheap fills |
| Qwen2.5-Coder-1.5B-Instruct-Hybrid / -NPU | ~1 GB | Lemonade registry (AMD Hybrid/NPU recipes only) | Halo NPU, not the 3060 | autocomplete on AMD silicon; on CUDA self-register the GGUF |
| Qwen3-Coder-30B-A3B-Instruct-GGUF | ~18 GB Q4 | Lemonade registry | Halo only (does not fit 12 GB) | code specialist if FN ever disappoints |
| EmbeddingGemma (2) | <1 GB | GUFO install ID; halogen NPU (**not** in Lemonade's registry) | Halo | embed |
| nomic-embed-text-v1 / v2-moe-GGUF | <1 GB | Lemonade registry | 3060 | embed |
| Qwen3-Embedding-0.6B/4B/8B-GGUF | 0.64 / 4.28 / 8.05 GB Q8_0 (registry) | Lemonade registry | 3060 | embed |
| bge-reranker-v2-m3-GGUF | 0.636 GB Q8_0 (registry) | Lemonade registry | 3060 | rerank |
| jina-reranker-v1-tiny-en-GGUF | <0.5 GB | Lemonade registry | 3060 | rerank, fastest |
| qwen3guard-gen-0.6b, decider-0.8b, qwen3-reranker-0.6b, qwen3.5-2b | <2 GB each | halogen `HALOGEN_NPU_MODELS` | Halo NPU (fabric-clock hold required) | guard, decider, rerank, tiny gen |
| DeepSeek-V4-Flash-IQ2XXS-Gufo | 92.7 GB | Lemonade registry | Halo | future alt primary to evaluate |

Notes on fit arithmetic for the 3060 (12 GB; sizes from the Lemonade registry,
verified 2026-12-03): Gemma-4-E4B Q4_K_M **5.97 GB** + Qwen3-Embedding-0.6B
Q8_0 **0.64 GB** + bge-reranker-v2-m3 Q8_0 **0.636 GB** + Coder-1.5B Q4
(~1.2 GB, self-registered) ≈ **8.4 GB of weights**. Two conditions make that
fit real, and both are config, not luck. First, `max_loaded_models` must go to
2: the pools are per type (§5.2), but Gemma *and* the autocomplete model are
both LLM type and evict each other at the default of 1. Second, `ctx_size`
must be capped (16384 above): the default −1 auto-resolves to the largest
window that fits, and a 128k Gemma KV allocation alone would crowd out the
rest, before the ~0.5–1 GB CUDA context each loaded model carries. Speeds are
still **assumed** bandwidth-bound estimates until §8 step 3 runs there.

## 5. Runtime inventory and limits

What each piece in the stack can and cannot do, from source read this session
(paths cited) rather than from memory.

### 5.1 GUFO

- One model per process. The docs suggest llama-swap for multi-model
  (`gufo/docs/internal/server.md`). `--sessions N` is concurrency *within* one
  model, not a second model.
- Routes (`docs/server.md` + `src/cli/serve/http_server.cpp`):
  `/v1/chat/completions`, `/v1/completions`, `/v1/responses`, Anthropic
  `/v1/messages` + `/v1/messages/count_tokens`, `/health`, `/ready`, `/props`,
  `/slots`, `/metrics` + `/v1/metrics` (llama-server-compatible Prometheus).
  `/v1/embeddings` exists only under `gufo serve embedding` — a separate
  process and modality. Rerank routes answer 501.
- NPU serving exists for `serve embedding|asr|tts --npu` only. No LLM on the
  NPU.
- Thinking control extensions ride on the chat body: `reasoning_effort`,
  `enable_thinking`, `max_thinking_tokens`. Any relay that rewrites the body
  can break them; one that forwards verbatim cannot.
- Measured on this host: §10. Byte-stable greedy output; the only runtime in
  the matrix that is.

### 5.2 Lemonade (lemond)

- Multi-model by design. `max_loaded_models` (default 1) applies **per model
  type**: the llm / embedding / reranking / transcription / image / tts pools
  are independent, so an LLM plus an embedder plus a reranker coexist by
  default (`docs/guide/configuration/multi-model.md`). LRU eviction per pool,
  pinning available, NPU backends mutually exclusive.
- The `cloud` backend is an OpenAI/Anthropic-wire relay
  (`src/cpp/server/backends/cloud/cloud_server.cpp`). `cloud install <provider>
  --base-url URL [--wire-format openai|anthropic]` discovers models from
  `GET base_url/models` and names them `<provider>.<upstream-id>`.
  `chat_completion()` (cloud_server.cpp:580) rewrites only the `model` field,
  adds a `max_tokens` alias when only `max_completion_tokens` was sent, and
  otherwise forwards the body — GUFO's thinking-control
  fields pass through untouched. Streaming injects
  `stream_options.include_usage` and swallows the usage frame.
- Cloud scope is chat-only by choice: embeddings, rerank, audio, and image are
  outside it (the header comment says so), and `responses()` throws
  UnsupportedOperationException. **This is the constraint that shapes §6.**
- Router: a virtual model (`collection.router`) picks per request from a
  policy — keyword/regex/length/has_tools conditions plus
  semantic-similarity/classifier/zero-shot signals, first-match wins,
  `default_model` fail-open. Register with `POST /v1/models/register` or
  `user_models.json`; test with `POST /v1/routing/validate`; the decision comes
  back in the `x-lemonade-route` header (`docs/api/router.md`).
- Agent launcher: `lemonade launch claude|codex|opencode|pi|junie`
  (`src/cpp/cli/agent_launcher.cpp`). Claude Code gets
  `ANTHROPIC_BASE_URL=http://localhost:13305` plus
  `ANTHROPIC_DEFAULT_OPUS/SONNET/HAIKU_MODEL` and
  `CLAUDE_CODE_SUBAGENT_MODEL` — all four set to the **same** launched model
  (lines 116–126). Pi gets `~/.pi/agent/models.json` + `settings.json` +
  optional `mcp.json`, with `--mcp` and `--codemode` flags. Codex gets a
  provider injected into `config.toml`. No aider support.
- Observability: `/v1/health` (loaded models, PIDs, residency, pins),
  `/v1/stats` (TTFT, rates, routing decisions), `/v1/system-stats`
  (CPU/RAM/GPU/NPU), `/metrics` Prometheus, `/v1/downloads`, WebSocket
  `/logs/stream`, `POST /v1/load|unload`.
- Native GUFO backend exists (`gufo | rocm` recipe,
  `docs/dev/backends-reference.md`: `guest | container | linux | amd_gpu
  (gfx1151)`, image `kyuz0/amd-strix-halo-toolboxes`). It runs GUFO inside a
  container with its **own** weight download — this is Option A in §6.2.

### 5.3 halogen (context: the NPU option)

`HALOGEN_NPU_MODELS` serves decider-0.8b, qwen3-embedding-0.6b,
qwen3-reranker-0.6b, qwen3guard-gen-0.6b, qwen3.5-2b and friends beside a GPU
model on one port (`halogen-flash-server/docs/NPU.md`). Three conditions, and
the third is the one that matters here. The GPU fabric clock must be held (a
`deploy/host/` systemd unit). Each NPU model costs host RAM beside the big
model. And halogen's NPU mode is documented as running beside *halogen's own*
GPU checkpoint — so pairing it with GUFO on the same box means a second engine,
a second weight copy, and the fabric-clock hold plus the upstream hang risk
(ROCm/TheRock#8709) applying while two engines share the SoC. **Unverified**
whether halogen will serve NPU models with no GPU checkpoint loaded. §9 item 1
gates on that check. Treat NPU models as phase 2, not day one.

### 5.4 llama.cpp on the 3060

Lemonade's `llamacpp` core tier covers CUDA sm_86 (the 3060). One `lemond` on
that box serves the full utility set natively — chat, autocomplete (FIM),
embeddings, rerank — with the same registry, metrics, and load/unload API as
the Halo. llama.cpp cannot mix ROCm and CUDA in one process, so the 3060 must
be a separate server regardless; making it a second `lemond` (rather than a
bare `llama-server`) buys the registry and monitoring for free.

## 6. Target architecture

### 6.1 Option B (recommended): Lemonade fronts native GUFO

GUFO stays exactly where it is. `lemond` registers it — and the 3060 box — as
`cloud` providers, and a router policy ties the fleet together.

```mermaid
graph TB
  subgraph Clients
    COPILOT["VS Code Copilot<br/>BYOK custom endpoint"]
    CONT["Continue<br/>roles fan-out"]
    CLAUDE["Claude Code<br/>(lemonade launch claude)"]
    PI["Pi<br/>(lemonade launch pi)"]
    CODEX["Codex CLI<br/>/v1/responses — direct"]
  end
  subgraph Halo["fedora-llm :13305 (lemond)"]
    ROUTER["router virtual model<br/>collection.router"]
    CLOUD1["cloud provider 'gufo'<br/>chat relay (§6.1)"]
    CLOUD2["cloud provider 'nvidia'"]
    LOCAL["native llamacpp<br/>(27B today, optional)"]
  end
  subgraph HaloGPU["Halo GPU"]
    G7777["GUFO :7777<br/>Flash-Next (primary)<br/>or 27B (swap)"]
  end
  subgraph Box3060["3060 box :13305 (lemond)"]
    E4B["Gemma-4-E4B<br/>utility chat"]
    AC["Coder-1.5B<br/>autocomplete"]
    EMB["Qwen3-Embedding-0.6B"]
    RER["bge-reranker"]
  end
  COPILOT --> ROUTER
  CLAUDE --> ROUTER
  PI --> ROUTER
  CONT -->|"chat/edit"| ROUTER
  CONT -->|"autocomplete/embed/rerank"| Box3060
  CODEX -.->|"direct (Responses API)"| G7777
  ROUTER --> CLOUD1
  ROUTER --> CLOUD2
  ROUTER -.-> LOCAL
  CLOUD1 --> G7777
  CLOUD2 --> Box3060
```

Setup, end to end (the scripts in §11 wrap exactly these commands):

```
# On the Halo — register native GUFO as a cloud provider.
# --allow-insecure-http is required whenever the provider has an API key and
# the base URL is plain http (cloud_server.cpp resolve_creds: key + http + no
# opt-in = every request blocked). GUFO needs no key, so the gufo hop works
# without it; keep the flag anyway so a future key does not silently break it.
lemonade cloud install gufo --base-url http://127.0.0.1:7777/v1 --allow-insecure-http
# Register the 3060 box's lemond as a second provider. If that lemond runs
# with LEMONADE_API_KEY, the flag is mandatory, and the key goes in
# LEMONADE_NVIDIA_API_KEY on the Halo.
lemonade cloud install nvidia --base-url http://fedora-gpu2:13305/v1 --allow-insecure-http
# Models appear as gufo.<id> and nvidia.<id>; verify:
curl -s localhost:13305/v1/models | python3 -m json.tool

# On the 3060 box — two chat-class models (Gemma + autocomplete) share the
# LLM pool. At the default max_loaded_models=1 they evict each other, and
# every autocomplete would reload over a sleeping Gemma. Raise the pool first:
lemonade config set max_loaded_models 2
lemonade config set ctx_size 16384   # -1 auto-sizes to the largest window that
                                     # fits — on 12 GB that is the whole card
# Then pull the native utility models:
lemonade pull Gemma-4-E4B-it-GGUF
lemonade pull Qwen3-Embedding-0.6B-GGUF
lemonade pull bge-reranker-v2-m3-GGUF
# Autocomplete: no CUDA GGUF recipe exists at this size in the registry.
# Self-register unsloth's Qwen2.5-Coder-1.5B Q4 as a user.* model
# (lemonade pull with local-checkpoint flags — custom-models.md), or run a
# bare llama-server beside lemond for /completions FIM.
```

Why this is the recommendation:

- **No duplicate weights.** Option A's container recipe pulls its own ~115 GiB
  copy of FN into container storage (`server_models.json` entry
  `Qwen3.8-Flash-Next-Gufo`, size 115.0). The relay uses the checkpoint already
  loaded.
- **You keep the build you control.** The nix build at
  `~/git/gufo/result/bin/gufo` and every flag in the "USE THIS" block stay
  authoritative. The container pins whatever GUFO the `kyuz0/amd-strix-halo-toolboxes`
  image shipped.
- **Forwarding preserves GUFO's extensions.** The relay rewrites the `model`
  field and adds compatibility aliases — a legacy `max_tokens` twin of
  `max_completion_tokens` (`cloud_server.cpp:519`) and
  `stream_options.include_usage` on streams, with the extra usage frame
  swallowed before the client. It does not touch `reasoning_effort`,
  `enable_thinking`, or `max_thinking_tokens`, so GUFO's thinking control
  survives the hop. §8 step 2's byte-identity gate is the check on that claim.
- **One endpoint, two machines, full metrics.** `/v1/stats` and `/metrics` on
  the Halo see proxied traffic; the 3060's `lemond` exports its own; Grafana
  scrapes both.
- **The launcher works against the fleet.** `lemonade launch claude --model
  gufo.REPLACE_FN_ID` starts Claude Code wired to FN through the router.

Accept the four gaps in §1 (Codex direct, embed/rerank off-proxy, Claude
launcher single-model, FN sessions) and the architecture is complete.

### 6.2 Option A (documented alternative): Lemonade owns GUFO in a container

`lemonade pull Qwen3.8-Flash-Next-Gufo` and let the `gufo:rocm` backend manage
the lifecycle. What it takes: Podman/crun with `--device /dev/kfd
--device /dev/dri`, `container_use_devices=true` under SELinux
(`docs/guide/configuration/container-backends.md`), ~115 GiB of additional disk
for the container's own copy, and a GUFO version chosen by the image. What you
get: one process manager for everything, load/unload/pin through the API, and
no hand-written serve command. What you lose: the nix build, the exact flags
(only `--ctx-size` and `--gufo-args` pass through), byte-stability guarantees
of *your* build, and 115 GiB of disk. If GUFO upstream and the container image
converge on defaults someday, Option A becomes the low-maintenance choice;
today it is a second system to babysit. Note what Option A does *not* fix: if
§8 step 2 shows real relay overhead, Option A keeps the same `lemond` hop, because
clients still reach the engine through the router. The lever for relay overhead is
client-side direct addressing (§7.1), not Option A. Option A is the answer to a
different problem — wanting one process manager for every model lifecycle.

### 6.3 Config: FN loaded as primary (the default)

The running FN serve command (unchanged) plus a router policy. The policy
shape below is the real `collection.router` schema from
`lemonade/docs/dev/router-policy.md` (checked 2026-12-03): rules are
`{ id, match, route_to }`, first match wins, no match falls open to
`default_model`, and every `route_to` must appear in `candidates` and
`components`.

```
# ~/.config/lemonade/my-router.json — validate first, register second
cat > ~/.config/lemonade/my-router.json <<'EOF'
{
  "version": "1",
  "model_name": "user.My-Router",
  "recipe": "collection.router",
  "components": ["gufo.REPLACE_FN_ID", "nvidia.Gemma-4-E4B-it-GGUF"],
  "routing": {
    "candidates": ["gufo.REPLACE_FN_ID", "nvidia.Gemma-4-E4B-it-GGUF"],
    "default_model": "gufo.REPLACE_FN_ID",
    "rules": [
      {
        "id": "doc-chores-to-gemma",
        "match": { "keywords_any": ["summarize", "rename", "typo", "format", "translate"] },
        "route_to": "nvidia.Gemma-4-E4B-it-GGUF"
      },
      {
        "id": "short-no-tools-to-gemma",
        "match": { "all": [{ "has_tools": false }, { "max_total_chars": 600 }] },
        "route_to": "nvidia.Gemma-4-E4B-it-GGUF"
      }
    ]
  }
}
EOF

# Dry-run the decision without registering or loading anything:
curl -s -X POST localhost:13305/v1/routing/validate \
  -H 'Content-Type: application/json' \
  -d '{"policy": {"version":"1","recipe":"collection.router",
       "components":["gufo.REPLACE_FN_ID","nvidia.Gemma-4-E4B-it-GGUF"],
       "routing":{"candidates":["gufo.REPLACE_FN_ID","nvidia.Gemma-4-E4B-it-GGUF"],
       "default_model":"gufo.REPLACE_FN_ID",
       "rules":[{"id":"doc-chores-to-gemma",
       "match":{"keywords_any":["summarize","rename","typo","format","translate"]},
       "route_to":"nvidia.Gemma-4-E4B-it-GGUF"}]}},
     "prompt": "summarize this changelog"}'

# Register (writes user_models.json; no download):
curl -s -X POST localhost:13305/v1/models/register \
  -H 'Content-Type: application/json' \
  -d @"$HOME/.config/lemonade/my-router.json"
```

Clients then send `"model": "user.My-Router"` and never choose again. Every
reply carries the matched rule id in the `x-lemonade-route` header (and
`x_lemonade_route` in the body); add `"route_trace": true` to see per-condition
scores while tuning. Exact candidate names come from `GET /v1/models` after
`cloud install` — the discovery names in the example above are placeholders
(**untested**: the precise `<provider>.<id>` strings depend on what GUFO's and
the 3060's `/v1/models` return; §8 step 1 pins them). Note the router is marked
*experimental* in the API docs; the deterministic conditions (keywords, sizes,
`has_tools`) are evaluated locally and need no model. Start with those; add
`semantic_similarity` or `llm` classifier conditions only after a week of real
traffic shows the keywords misfiring (§9).

### 6.4 Config: 27B as primary

Two variants, because "27B primary" means different things on this hardware:

**Variant 1 — swap the Halo GPU.** Stop FN, start 27B on 7777 with the command
verified in [GUFO Setup Fedora.md](../GUFO/GUFO%20Setup%20Fedora.md)
(`--speculative dflash2 --sessions 4 --context 32768 --think on
--reasoning-effort high --reasoning-budget 4096`). The cloud provider needs no
change — it relays to 7777 whatever is loaded. Point the router default at
the 27B's `gufo.<id>`. This is the config when tool-use quality matters more than
prefill speed; the 27B's decode is 33 t/s against FN's 52 (§10).

**Variant 2 — 27B beside FN on the same box.** Both at once does not fit: FN
reserves per-session state at ctx 262144 (`gufo/docs/internal/server.md:73`:
`--context` is per session) and the 27B probe took 33.5 GiB GPU even at
sessions=1 (2026-12-02). The honest "both available" config is FN on the Halo
plus a *quantized* 27B-class model on the 3060 — but Q4 27B (~16 GB) does not
fit 12 GB, so the 3060's answer to "second big model" is Qwen3-Coder-30B-A3B
territory on the Halo or nothing. Practical reading: keep the swap (Variant 1)
and let the router's default flip per work-season, not per request.

### 6.5 Balancing across the two machines

| Traffic | Owner | Rationale |
| --- | --- | --- |
| Agent chat, reasoning, long context | Halo FN (GUFO) | Only the Halo holds FN; 1262 t/s prefill swallows tool-result re-sends |
| Utility chat, doc passes, Haiku-role calls | 3060 (Gemma-4-E4B) | Keeps the Halo's single session free for deep work |
| Autocomplete | 3060 | Latency-critical; must never queue behind an FN generation |
| Embed / rerank | 3060 | Off-proxy anyway (§5.2); bursty, tiny |
| Batch jobs (bench runs, corpus indexing) | Scheduled on the Halo | FN's sessions=1 means batch and interactive contend — run batches when the router is quiet, or raise `--sessions` (§8 step 4) |
| Guard/classifier (later) | Halo NPU | Free silicon once the fabric-clock unit is installed (§9) |

Rule of thumb: the Halo answers *thinking*, the 3060 answers *reflexes*.
Anything a human waits on synchronously (autocomplete, rerank, short lookups)
must not share a queue with a 4096-token thinking block.

## 7. Client wiring

Each client below gets its verified capability, the config that follows from
§6, and what does *not* work. Capability claims come from the source or vendor
docs checked 2026-12-03; anything else is labeled.

### 7.1 Continue (VS Code) — per-role fan-out

Continue gives every model entry its own `provider`, `model`, and `apiBase`,
and roles are assigned per entry (docs.continue.dev, model-roles pages). That
means Continue is the one client that does not need the router for the split:
it can address the Halo and the 3060 directly, role by role. Lemonade also
ships a first-class Continue provider (`docs/integrations/continue.md`, default
`http://localhost:13305`), but the generic `openai` provider works identically
and keeps the config portable.

Revised `config.yaml` for the fleet (replaces the all-on-LM-Studio version in
[docs/Continue/config.yaml](../Continue/config.yaml)):

```yaml
name: Fleet Config
version: 1.0.0
schema: v1

models:
  # Deep work -> router on the Halo (router picks FN vs Gemma per request)
  - name: Fleet Router
    provider: openai
    model: user.My-Router
    apiBase: http://fedora-llm:13305/v1
    roles:
      - chat
      - edit
      - apply

  # Deterministic override: agent-mode users can pick FN explicitly
  - name: Flash-Next direct
    provider: openai
    model: gufo.REPLACE_FN_ID      # cloud-discovered name on the Halo
    apiBase: http://fedora-llm:13305/v1
    roles: []          # dropdown-only

  # Reflex work -> the 3060 box. Dropdown-only: the router owns chat/edit/
  # apply, and two models claiming one role makes the answer depend on a
  # picker, not the architecture. Pin this entry when you want Gemma explicitly.
  - name: Gemma utility
    provider: openai
    model: Gemma-4-E4B-it-GGUF     # addressed direct: no nvidia. prefix
    apiBase: http://fedora-gpu2:13305/v1
    roles: []

  - name: Coder autocomplete
    provider: openai
    model: user.Qwen2.5-Coder-1.5B     # self-registered GGUF — see §6.1 note
    apiBase: http://fedora-gpu2:13305/v1
    roles:
      - autocomplete

  - name: Qwen3 embed
    provider: openai
    model: Qwen3-Embedding-0.6B-GGUF
    apiBase: http://fedora-gpu2:13305/v1
    roles:
      - embed

  - name: bge reranker
    provider: openai
    model: bge-reranker-v2-m3-GGUF
    apiBase: http://fedora-gpu2:13305/v1
    roles:
      - rerank
```

Two changes from today's file worth naming. First, the 27B entry loses its
`embed` and `rerank` roles: Continue's own role docs recommend purpose-built
embedding and rerank models, and the 3060 serves both for less latency than a
27B forward pass. Second, `chat` points at the router, so the doc-chores rules
from §6.3 apply to Continue traffic too. If you would rather Continue's choice
be final, point `chat` at the `gufo.REPLACE_FN_ID` entry and let the router serve
only the harnesses that cannot pin a model.

### 7.2 VS Code Copilot — BYOK custom endpoint

VS Code supports a Custom Endpoint provider with three API types: Chat
Completions, Responses, and Anthropic Messages
(code.visualstudio.com, model-providers / language-models pages, checked
2026-12-03). Point it at GUFO or at the router and Copilot chat runs on local
models.

- **Endpoint choice**: `http://fedora-llm:7777/v1` (Chat Completions) for
  FN-direct, or `http://fedora-llm:13305/v1` for routed. GUFO also serves
  `/v1/responses` natively, so the Responses API type works against 7777 too.
- **Utility models**: `chat.utilityModel` and `chat.utilitySmallModel` are
  separate settings, so Copilot's background tasks (title generation,
  classification) can point at the 3060 while chat stays on FN.
  **Untested**: whether a BYOK custom-endpoint model can be named in the
  utility settings on your VS Code build — the settings exist, the
  allow-listing of custom models against them is version-dependent.
- **Limits to accept**: BYOK gives no inline completions (autocomplete stays
  with Continue or Copilot cloud), semantic search and workspace embeddings
  remain Copilot-service features, and organizations can disable BYOK. The
  agent host may need `chat.agentHost.byokModels.enabled`.
- Lemonade's own docs treat Copilot as an MCP client only
  (`docs/api/mcp.md`) — Copilot can *call* Lemonade as a tool; that is not the
  same as Copilot running on it. The BYOK route above is a VS Code feature,
  not a Lemonade one.

### 7.3 Claude Code — `lemonade launch claude` plus two overrides

`lemonade launch claude` sets `ANTHROPIC_BASE_URL` to the Lemonade origin and
`ANTHROPIC_AUTH_TOKEN`, then writes the launched model into **four** variables
(`agent_launcher.cpp:116-126`): `ANTHROPIC_DEFAULT_OPUS_MODEL`,
`ANTHROPIC_DEFAULT_SONNET_MODEL`, `ANTHROPIC_DEFAULT_HAIKU_MODEL`, and
`CLAUDE_CODE_SUBAGENT_MODEL`. One model everywhere — the launcher has no flag
for a split (**confirmed absent**, harness research §3).

The big/small split you want is a two-line override after launch:

```
lemonade launch claude --model gufo.REPLACE_FN_ID --directory ~/git/gufo
# In the same shell, before claude starts (or wrap it):
export ANTHROPIC_DEFAULT_HAIKU_MODEL=nvidia.Gemma-4-E4B-it-GGUF
export CLAUDE_CODE_SUBAGENT_MODEL=nvidia.Gemma-4-E4B-it-GGUF
```

Claude Code reads Haiku as its background/small model, so the split sends
summaries and subagent scrub-work to Gemma on the 3060 while Sonnet/Opus slots
keep FN.

Know what the relay hop costs you. The Anthropic gateway translates
`/v1/messages` to OpenAI chat both ways, and the translation is lossy:
`thinking` maps only to `enable_thinking` true/false
(`routes/anthropic/messages.cpp:668-675`), so `reasoning_effort` and
`budget_tokens` never reach GUFO through 13305; dropped fields surface in an
`X-Lemonade-Warning` header; and only `/v1/messages` is registered (line 805),
so `count_tokens` has no route. GUFO's native `/v1/messages` on 7777 takes the
full Anthropic body — effort and budget included — with
`ANTHROPIC_BASE_URL=http://fedora-llm:7777` and any key. That path skips
Lemonade's metrics but loses nothing. Default to the launcher for the metrics;
switch to 7777 when a session needs effort control (§8 step 5 tests which
matters more).

### 7.4 Pi — `lemonade launch pi`, multi-model by design

`lemonade launch pi` writes `~/.pi/agent/models.json` (provider `Lemonade`,
`baseUrl http://localhost:13305/v1`, `api openai-completions`, every downloaded
chat model registered) plus `settings.json`, preserving unrelated entries, with
`--mcp` for Lemonade's MCP tools and `--codemode` available
(`docs/integrations/pi.md`). Pi then switches models mid-session (`/model`,
Ctrl+P) with per-model thinking levels (`thinkingLevelMap`) — the cleanest
multi-model client in the set (upstream docs, earendil-works/pi).

Subagents are **not built into Pi** — upstream says so explicitly and ships a
`subagent/` extension as the example. With the router in place, the extension
gets what it needs without any Pi-side fleet config: spawn a subagent pointed
at `user.My-Router` and the policy decides its model per prompt.
**Untested**: running the extension against Lemonade specifically; the
interface is Pi-side and the endpoint is plain OpenAI, so risk is low.

### 7.5 Codex CLI — direct to GUFO, permanently

Codex speaks the Responses API. Lemonade's cloud relay throws
UnsupportedOperationException on `responses()` (cloud_server.cpp), so routed
Codex fails the moment Codex uses its native wire. GUFO serves `/v1/responses`
natively. The Codex profile therefore points at `http://fedora-llm:7777/v1`
and stays there. `lemonade launch codex` exists and injects a provider into
`config.toml`, but for Codex specifically it buys nothing over a static
profile — use it only if you want the API-key plumbing.

### 7.6 What each client can and cannot do across models

| Client | Multi-model today | Per-role split | Routing via Lemonade | Notes |
| --- | --- | --- | --- | --- |
| Continue | Yes — per-entry `apiBase` | Yes — all six roles | Optional (chat via router) | The only client that can use embed/rerank roles |
| Copilot chat | Yes — BYOK + utility settings | Partial — utility override | Yes (custom endpoint) | No inline completions on BYOK |
| Claude Code | Via env vars | Yes — Haiku/subagent override | Yes, lossy — `thinking` maps to on/off only; no `count_tokens` | Launcher forces one model; override after. Effort control needs direct 7777 |
| Pi | Yes — models.json, /model | Via extension | Yes (launcher writes it) | Subagents = extension, not built-in |
| Codex CLI | Provider-per-profile | No | **No** — Responses API gap | Direct to GUFO 7777 |
| bench_any.sh / scripts | n/a | n/a | n/a | Point at any endpoint; §8 uses this |

## 8. Verification plan

Five steps, in order. Each names the command, the pass condition, and what a
failure changes in this report. Steps 1–2 gate the architecture; 3–5 gate the
details. The scripts in §11 automate steps 1–4.

**Step 1 — cloud discovery smoke test.** After `lemonade cloud install gufo
--base-url http://127.0.0.1:7777/v1`, check `GET :13305/v1/models` lists
`gufo.REPLACE_FN_ID`. The relay's discovery keeps an entry when it is chat-capable;
for a bare `/v1/models` response it falls back to name inference
(`cloud_server.cpp:112`, `infer_type`), and FN's id contains none of the
embed/rerank/audio tokens, so it should pass. Install with
`--allow-insecure-http` (§6.1) or a keyed provider blocks every request.
**Pass:** FN appears; a chat request through 13305 returns the same completion
as 7777 at temperature 0. Record the exact id and where it came from — the
router policy, Continue's direct entry, and the Claude overrides all pin it,
and a checkpoint rename or a `--served-model-name` change silently breaks all
three. **Fail:** GUFO's models payload confuses the classifier; the fix is a
per-model override (the discovery code mentions one) or Option A. This is Q2 in
PLAN.md.

**Step 2 — proxy overhead.** The number that decides whether Option B stands
unchanged. Run the existing suite against both endpoints on the same idle host
(`host_state.sh` first):

```
# On fedora-llm, FN loaded, nothing else running:
CONC=1 REPS=3 PROFILE=gufo TAG=proxy-c1 OUTDIR=~/git/bench/proxy-$(date +%F) \
  bash ~/git/bench/bench_any.sh http://127.0.0.1:13305 "gufo.REPLACE_FN_ID"
CONC=1 REPS=3 PROFILE=gufo TAG=direct-c1 OUTDIR=~/git/bench/proxy-$(date +%F) \
  bash ~/git/bench/bench_any.sh http://127.0.0.1:7777
python3 ~/git/bench/compare_matrix.py \
  ~/git/bench/proxy-$(date +%F)/proxy-c1.json \
  ~/git/bench/proxy-$(date +%F)/direct-c1.json
```

Both runs use `PROFILE=gufo` and it works through the relay too:
`serving_bench.py` sets `stream_options.include_usage` itself (line 366), and
the relay only swallows usage-only frames when *it* injected the request
(`cloud_server.cpp:810` — "the client asked for whatever usage frames arrive,
so relay bytes verbatim"), so GUFO's `usage.gufo` metrics extension arrives
intact on both paths and the artifacts stay directly comparable.

**Pass:** decode within ~2% and TTFT within ~50 ms of direct; greedy outputs
byte-identical (the relay must not perturb tokens — if it does, stop and
re-read `rewrite_model_field`). Expect the cost to land on **TTFT, not decode**:
the relay parses and re-serializes the whole body per request
(`cloud_server.cpp:556,584`), so a long prompt is buffered and dumped once, and
streaming re-frames every SSE chunk. Decode rate should be untouched because
the engine paces it. **Fail large:** measure again with streaming off to
isolate SSE re-framing, then use client-side direct addressing (§7.1) for the
latency-critical roles — Option A does not remove the `lemond` hop (§6.2).

**Step 3 — 3060 box bring-up.** Install Lemonade, set
`max_loaded_models 2` and `ctx_size 16384` (§6.1 — without them Gemma and the
autocomplete model evict each other), pull the three utility models, then run
`bench_any.sh` against it from the Halo with the same coding suite at C1.
**Pass:** every role answers; Gemma decode is recorded (replaces the *assumed*
speeds in §4.2); **autocomplete TTFT measured over LAN is under ~150 ms** —
this is the plan's most likely silent failure, because LAN plus the `lemond`
hop plus pool churn stacks up, and §4.1's target is first-token only. Also
probe Continue's `embed` and `rerank` roles against Lemonade's actual response
shapes before trusting §7.1: the generic `openai` provider covers embeddings,
but rerank wire formats diverge across providers (**unverified**). **Fail:**
CUDA recipe missing on that install — check `lemonade backends` before
debugging anything. Note `llamacpp` defaults to `--parallel 1`
(`llamacpp_server.cpp:159`); raise it through `llamacpp_args` if concurrent
autocomplete matters.

**Step 4 — FN concurrency.** `--context` in GUFO is **per session**
(`docs/internal/server.md:73`), so state scales as sessions × context. FN at
ctx 262144 sessions=1 already takes ~91.8 GiB (§10.3), so `--sessions 4` at
full context cannot start on 128 GB. Raise sessions **and cut context
together**: `--sessions 4 --context 32768`, the shape already verified for the
27B in [GUFO Setup Fedora.md](../GUFO/GUFO%20Setup%20Fedora.md). Rerun C2/C4.
**Pass:** output tok/s at C2 rises well past the 49.5 measured at sessions=1
(§10.1). **Fail:** FN's scheduler serializes regardless — then the router must
keep FN single-tenant and send *all* concurrent small traffic to the 3060,
which is what §6.5 already assumes. Record the context you settled on: a
smaller window changes what the router may safely send.

**Step 5 — router behavior and the Claude path.** Register `user.My-Router`
(§6.3), send the validation prompts, then check `x-lemonade-route` on real
replies for a day. Watch the `short-no-tools-to-gemma` rule first: a 600-byte
no-tools bound also catches short-but-deep questions ("why does this build
fail?"), which belong on FN. If it misfires, require a chore keyword *and* the
length bound rather than either alone. **Then smoke-test Claude Code through
the relay** — tool calls, a thinking block, and a long context. The Anthropic
gateway translates to OpenAI chat and maps `thinking` only to
`enable_thinking` true/false (`routes/anthropic/messages.cpp:668-675`), so
`reasoning_effort` and `budget_tokens` do **not** cross it, and it registers
`/v1/messages` only (line 805) — no `count_tokens`. Watch for
`X-Lemonade-Warning` headers listing dropped fields. If Claude Code needs
GUFO's effort control, run it direct on 7777 (§7.3) instead of through the
launcher. **Fail on routing:** tighten keywords first, add a
`semantic_similarity` classifier with `nomic-embed-text-v1-GGUF` on the 3060
second (the classifier's `model` must be a component — see
`docs/dev/router-policy.md`).

## 9. Growth path

In order of value per effort, once §8 passes:

1. **NPU guard/classifier tier.** First answer the §5.3 question: can halogen
   serve `HALOGEN_NPU_MODELS` with no GPU checkpoint loaded, while GUFO holds
   the GPU? If it needs its own FN copy, this item costs 60+ GiB of disk and a
   second engine on the SoC, and the cheaper answer is the same small models on
   the 3060. Only after that check: install halogen's `deploy/host/`
   fabric-clock unit and set `HALOGEN_NPU_MODELS` for qwen3guard + decider.
   Check the startup memory line before enabling, and mind the upstream NPU
   hang (TheRock#8709). This is where the router's `classifier` conditions
   eventually run for free.
2. **Semantic router conditions.** After real traffic, replace the keyword
   rules that misfire with `semantic_similarity` classifiers (§8 step 5). No
   new hardware.
3. **A second 12 GB card or eGPU for the 3060 box.** Two cards in one box
   double utility throughput; llama.cpp still cannot mix ROCm+CUDA, so nothing
   changes architecturally — the second card is another `lemond` provider. The
   USB4 eGPU route on the Halo works but steals Halo bandwidth; the cheaper
   answer is another cheap NVIDIA box on the LAN.
4. **New big models land in the same slot.** DeepSeek-V4-Flash-IQ2XXS (92.7
   GB, registry) or the next FN evaluate as a swap on 7777 — the router,
   clients, and 3060 roles never notice. Bench with the existing
   `bench_any.sh` before promoting.
5. **Retire LM Studio on the desktop** once Continue + Copilot are happy on
   the fleet. `lms.service` loads three models at boot; freeing the 4070 Super
   is a later decision — a desktop `lemond` could serve autocomplete with zero
   LAN latency if step 3 shows autocomplete latency matters more than disk.

## 10. Measured data

All Halo numbers: fedora-llm, GUFO dev `9ed257a` (nix build),
coding-suite-v1 (8 cases: code-explain, refactor, code-gen, tool-use, doc-qa;
sha 7f8604cf…), greedy, `max_tokens` 256, REPS=3, artifacts under
`~/git/bench/`. Suite numbers are honest — the earlier synthetic-repeat prompt
inflated draft acceptance (84% vs 65%).

### 10.1 Qwen3.8-Flash-Next serving (2026-12-03, port 7777, sessions=1)

| C | Req p50 ms | TTFT p50 ms | ITL p50 ms | Prefill t/s | Decode tg | Aggregate t/s | Output t/s | Draft acc |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 5535 | 4151 | 19.23 | 1262 | 52.25 | 174.8 | 43.5 | 65% (3675/5655) |
| 2 | 7040 | 7630 | 19.22 | 1273 | 52.26 | 198.7 | 49.5 | 65% |
| 4 | 12487 | — | — | — | 52.17 | 198.4 | 49.4 | 65% |

C2/C4 carry the bench warning "exceeded the server's reported logical capacity
1" — the flat output column *is* the sessions=1 serialization, and the C2/C4
TTFT inflation is queueing, not prefill. Per-category at C1: doc-qa decodes
fastest (71.0 t/s, 71.8% acceptance), refactor slowest (49.3, 63.0%). Exact
matches: 24/24 at C1 against self. **Action:** §8 step 4.

### 10.2 Qwen3.8-27B runtime matrix (2026-12-02, coding-suite-v1)

| Runtime | C | Decode t/s | Prefill t/s | TTFT p50 ms | Aggregate out t/s | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| GUFO (dflash2, sessions 4, ctx 32768) | 1 | 33.2 | 418 | 1633 | — | draft acc 0.52 |
| GUFO | 2 | — | — | — | 38.2 | queue 7 ms — sessions 4 works |
| GUFO | 4 | — | — | — | 44.7 | |
| Lemonade llamacpp | 1 | 23.6 | 294 | — | — | draft acc 0.63, slower anyway |
| Lemonade llamacpp | 4 | — | — | — | 19.4 | serializes, parallel=1 |

GUFO wins every cell: decode 1.41x, prefill 1.42x, C4 aggregate 2.3x.
**Determinism:** GUFO byte-stable 8/8 cases × 3 reps at temperature 0;
Lemonade produced 2–3 distinct completion hashes on 6/8 code cases. This table
is why GUFO stays the engine (§1).

### 10.3 FN vs 27B, same suite, same host

| Metric | FN (sessions 1) | 27B (sessions 4) |
| --- | --- | --- |
| Decode t/s | 52.25 | 33.2 |
| Prefill t/s | 1262 | 418 |
| Draft acceptance | 65% | 52% |
| Context | 262144 | 262144 native (YaRN N/A) |
| GPU at full ctx | ~91.8 GiB used | 33.5 GiB (sessions 1 probe) |

FN is faster on every axis measured. The 27B earns its place on output quality
judgments you make by hand, not on any number in this table — which is why §6
keeps FN primary and treats the 27B as a deliberate swap.

### 10.4 Offline reference (2026-12-01, `gufo bench`, 27B)

tg128 AR 12.46; DFlash2 27.37 (2.2x); pp2048 AR 715.4, dflash2 −7.7% draft
overhead; pp30000@60k 417.8, @120k 306.5. Beats GUFO upstream's published
baselines on every cell. Serving decode (33.2) sits between offline AR (12.5)
and offline draft (27.4) as expected once the suite's realistic prompts replace
the synthetic ones.

### 10.5 What is *not* measured

- 3060 speeds for any model — **assumed** bandwidth-bound estimates only
  (§4.2). §8 step 3 replaces them.
- Relay overhead — **assumed** small. §8 step 2 replaces it.
- Gemma-4-E4B quality on your doc-maintenance work — untested; run it through
  real week-one traffic before trusting the router rules to it.
- NPU model latency — halogen's own numbers apply to *its* host setup; treat
  them as indicative. Whether halogen serves NPU models **without loading a
  GPU checkpoint beside them** is unverified — its docs describe them running
  beside the Flash model, which on this stack would mean a second engine and a
  second weight copy next to GUFO (§9 item 1 gates on this).
- Continue's `rerank` role against Lemonade's rerank response shape — the
  generic `openai` provider is documented for chat/embed; rerank wire formats
  diverge. §8 step 3 probes it.
- Claude Code through the relay (tool calls, thinking, context metering) —
  §8 step 5.

## 11. Scripts and sample configs

Everything lives in
[`scripts/Model_choice/`](../../scripts/Model_choice/) (AI_Tooling repo).
Docs-first rule: each script is the appendix to the section named beside it.

| File | Section | What it does | Runs on |
| --- | --- | --- | --- |
| `setup_fleet.sh` | §6.1 | `cloud install gufo` + `cloud install nvidia` + register `user.My-Router` + validate | fedora-llm |
| `setup_3060.sh` | §6.1 | `lemonade pull` the utility set; prints the exact ids for the router policy | 3060 box |
| `my-router.json` | §6.3 | The router policy, placeholders marked | fedora-llm |
| `continue-config.yaml` | §7.1 | The fleet Continue config | desktop |
| `verify_proxy.sh` | §8 steps 1–2 | Discovery check + paired bench + compare | fedora-llm |
| `fn_sessions_test.sh` | §8 step 4 | Restarts FN at sessions 4, reruns C2/C4, restores | fedora-llm |

On-target validation for every bash file: `bash -n <file>` before first run
(the drafting host is Windows; a local pass proves nothing). The FN restart in
`fn_sessions_test.sh` uses SIGTERM only — never `kill -9` on a GUFO server
(leaks GTT; see [GUFO Setup Fedora.md](../GUFO/GUFO%20Setup%20Fedora.md)).

## 12. Failure modes and security

### 12.1 What breaks, and what survives

`lemond :13305` is the single point of failure this design creates. Today each
client talks to its own engine; tomorrow most of them share one router.

| Failure | Loses | Keeps |
| --- | --- | --- |
| `lemond` on the Halo dies | Copilot, Claude Code, Pi, Continue chat/edit/apply — every routed path | Codex (direct 7777), Continue autocomplete/embed/rerank (direct 3060), and **GUFO itself keeps serving** — the engine is untouched |
| GUFO on 7777 dies | Everything routed to FN, plus Codex | The 3060 roles; the router answers with a backend error, not a hang |
| The 3060 box dies | Autocomplete, embed, rerank, Gemma utility, and the router's Gemma rules (fail-open sends them to FN) | All deep work. Continue's `edit`/`chat` keep working on FN |
| LAN link flaps | Every cross-box call | Halo-local paths. Autocomplete is the loudest symptom |

Two consequences worth deciding on now. First, GUFO outlives the router: if
`lemond` is down, `curl http://fedora-llm:7777/v1/chat/completions` still
works, so the emergency path is a temporary client retarget, not a rebuild.
Second, the router's fail-open is a feature here — a dead 3060 degrades to
"everything on FN" rather than "nothing works."

Run `lemond` under a restart policy (the systemd unit name is a build option,
`LEMONADE_SYSTEMD_UNIT_NAME`, default `lemond`) and add it to the Grafana view
that already watches node-exporter on this host. §8 step 5 should include a
deliberate `kill` of `lemond` mid-stream to confirm what each client shows.

### 12.2 Security posture (accepted risk, stated)

Nothing in this design authenticates on the LAN.

- GUFO 7777 has no authentication at all. It must stay LAN-only; never publish
  it.
- Lemonade on a non-loopback bind without `LEMONADE_API_KEY` leaves every
  endpoint open — model management, `/mcp`, the Anthropic routes
  (`docs/api/internal.md`). `LEMONADE_ADMIN_API_KEY` covers only `/internal/*`.
- The `cloud` relay over plain `http` requires `--allow-insecure-http` (§6.1),
  which is the honest way to say the key crosses the LAN in cleartext.

For a trusted home LAN with Tailscale available, that is a reasonable trade.
Record it as accepted, and apply the host's existing firewall convention to
both boxes before the first real client:

```
semanage port -a -t http_port_t -p tcp 13305
firewall-cmd --add-port=13305/tcp --permanent --zone=FedoraWorkstation
firewall-cmd --reload
```

Scope 13305 and 7777 to the LAN and Tailscale only. If the fleet ever needs to
survive an untrusted network, set `LEMONADE_API_KEY` on both `lemond` instances
and put the keys in `LEMONADE_NVIDIA_API_KEY` on the Halo — the relay supports
it, and §6.1's flag is already in place.

## My setup

Deployed state as this report was written (2026-12-03):

- fedora-llm: GUFO `9ed257a` serves FN on 7777 (UD-Q4_K_XL + MTP-Q8_0, ctx
  262144, think on, effort high, budget 4096, sessions default 1). lemond
  runs with Qwen3.8-27B-GGUF loaded; no cloud providers and no router policy
  registered yet. 27B weights at `~/.local/share/gufo/models/qwen27-q4/`.
- Desktop: Continue runs `docs/Continue/config.yaml` (all roles on LM Studio
  1234). The fleet replacement is staged at
  `scripts/Model_choice/continue-config.yaml`, not installed.
- 3060 box: nothing installed yet; hostname placeholder `fedora-gpu2`.
- Bench artifacts: `~/git/bench/qwen27-matrix-2026-12-02/`,
  `~/git/bench/fn-suite-2026-12-03/` (the §10 tables).
- Next actions in order: §8 step 1 (discovery), step 2 (proxy overhead),
  §6.1 3060 bring-up, then the client switches in §7.
