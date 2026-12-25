# Basalt Chat Request Hygiene — Forge serve (Qwen4-35B-A3B)

Client-side settings that matter when a harness (opencode, OpenHands, Copilot,
scripts) talks to the Basalt serve on Forge (`http://forge:8000`). Written
2026-12-17 after the performance/precision/quality/thinking review of the
Forge setup. Every claim here was checked against the deployed 0.8.0 serve
(`/props`, `/metrics`) or the shipped docs (`serve/docs/`).

## Notes and Tips

- The serve runs as the systemd user unit `basalt.service`; the flags live in
  `~/.local/bin/basalt-guard.sh` (env-overridable). Restart with
  `systemctl --user restart basalt` — never kill the process by hand.
- Current guard flags (config of record 2026-12-22 evening, second change):
  `kv int8`, `max-context 524288`, `max-running 4`, `ple-io ram`,
  `vision dynamic`, `drafter dflash2`, `fit-max-tokens on`, plus
  `kv-pool 128k` (held floor; the live serve kept its original 256k floor
  until the next owner restart — check `/props` before quoting) and
  conversation cache `2048 MiB RAM / 20480 MiB disk`. The
  `basalt.service.d/context.conf` drop-in is the single source of truth;
  values ship from `AI_Tools_Benchmarking/scripts/forge/` via
  `deploy_basalt_serve.ps1`. Supersedes the tuned-round T5 config
  (2026-12-18: 512k @ 2 slots, no floor, no cache) — rationale and bench:
  `AI_Tools_Benchmarking/docs/benchmarks/results/Forge-Basalt-NewConfig-
  Bench-2026-12-22.md`.
- Runtime is **Basalt v0.11.0** on Forge (since 2026-12-25; measured
  2026-12-22 at v0.10.0). Its serve banner prints
  `verify-window=8` where v0.8.0 printed `spec=8` (unchanged in v0.11.0) — same auto thinking-block
  cap, renamed field. The think-block overhead makes decode numbers from the
  0.8.0 era non-comparable in absolute terms.
- `/props` reports the effective defaults; check it before quoting a number.

## Temperature

The serve default is the model file's: **temperature 1.0, top_p 0.95, top_k 20**
(`/props` `default_generation_settings`). That is the vendor's creative default,
not a good default for every job. A request's own `temperature` always wins, so
set it per harness:

| Use | temperature | Why |
|---|---|---|
| Coding / agent / JSON output | `0` | Greedy stays exact under every other setting (Basalt docs: "Greedy requests stay exact"). Required for reproducible benches. |
| General chat | `0.4`–`0.7` | Keeps some phrasing variety without the ramble risk of 1.0. |
| Creative writing | `0.8`–`1.0` | What the 1.0 default is actually for. |

To change the server-wide default instead of per-client, the guard can pass
entry-scope `--temperature N` (also `--top-p`, `--top-k`, `--min-p`,
`--seed`, ...): "default for requests that leave it out, over the model file's".
Not set today — clients are expected to send their own value.

## Output cap (max_tokens)

There is **no server-side default output cap** in Basalt: a request that omits
`max_tokens` (or sends 0/-1) may use the whole rest of the context, and the
guard does not add one. What the guard does set is `--fit-max-tokens`, which
clamps an over-large request to the room left instead of answering 400.
Practical consequences for harnesses:

- A reasoning model with no cap can think for tens of thousands of tokens on a
  262k context before answering. Send an explicit `max_tokens` (or
  `max_completion_tokens`) sized to the task: 256–1k for chat, 4k–16k for
  agentic turns with thinking on.
- `answer-room auto` (the default) reserves a quarter of the cap (min 512) for
  the answer when thinking is on, so a too-small cap starves the answer, and no
  cap means no reserve pressure at all.
- Basalt's own model docs put a floor of 1,024 tokens when thinking is on
  (2,048 for quality-sensitive work); a 512 cap can end with `length` before
  the answer starts.

## Thinking / reasoning knobs

The serve supports `reasoning_effort` (`none|low|medium|high|xhigh|max`),
`enable_thinking`, and token budgets (`reasoning_budget_tokens`,
`thinking_budget_tokens`, `reasoning_budget`, Anthropic `thinking.budget_tokens`
— first named wins, off from any of them wins overall). Model default effort is
`high`.

- Deterministic or fast paths: send `reasoning_effort: "none"` explicitly.
  Do not rely on the harness omitting the field — omission means the template
  default (`high`), which is slow and non-reproducible.
- Entry-scope server defaults exist for the same knobs (`--reasoning-effort`,
  `--reasoning-budget-tokens`, `--thinking-temperature`); none are set in the
  guard today.

## preserve_reasoning (multi-turn thinking)

`chat_template_kwargs.preserve_reasoning: true` keeps earlier turns' thinking
blocks in the prompt on later turns. The serve advertises
`supports_preserve_reasoning: true` in `/props` `chat_template_caps`.

- Benchmarks and harnesses that replay conversations should send it **true**
  (this is what the Strata bench protocol does — `preserve_thinking: true`);
  it changes nothing for single-turn requests.
- Harnesses that strip assistant reasoning from history should send **false**
  (or omit it) so the template does not expect blocks the client dropped.
- Whichever way a harness goes, it must be consistent across turns — flipping
  mid-conversation changes the prompt shape between turns.

## Quick check from the host

```bash
curl -s http://127.0.0.1:8000/props | python3 -m json.tool | head -20
curl -s http://127.0.0.1:8000/metrics | python3 -c 'import json,sys
m=json.load(sys.stdin)
for r in m["requests"][-5:]:
    print(r.get("finish"), r.get("output_tokens"), "drafts",
          r.get("drafts_offered"), r.get("drafts_accepted"),
          "len", r.get("draft_len"), "dtok_s", r.get("decode_tok_s"))'
```

`draft_len` near 1.0 with `finish: length` on a short reply is the signature of
a missing `max_tokens` colliding with the thinking budget; `draft_len` 3–5 on
normal prose means the dflash2 drafter is doing its job.
