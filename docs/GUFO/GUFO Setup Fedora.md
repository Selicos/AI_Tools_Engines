# GUFO Setup Fedora

Note: split out model download from runtime, centralize to specific path under !/models, and focus the runtiem docs on the runtime themselves with best commands/settings for preferred models. Then create a core document for launching models with preferred runtimes like exists in the gufo docs (as an example)

## Install base requirements missing on Fedora

sudo dnf install nix tbb -y

## Pull down the repos for the project

mkdir git
cd git
git clone <https://github.com/gufo-org/toolboxes.git>
git clone <https://github.com/gufo-org/gufo.git>

## cd to the gufo.git dir

cd gufo

## Build and test

sudo nix build
./result/bin/gufo diagnose

alternatively:
  git fetch
  git pull

**Qwen4-35B-A3B needs the `qwen4exp-family` branch.** `main` has no `qwen4exp`
architecture and rejects the file. Check the built binary before benchmarking:

    ./result/bin/gufo diagnose | grep qwen4_35b_a3b

A `result` symlink left over from an earlier build points at the wrong tree and
fails every probe in seconds. See the Qwen4-35B-A3B section of the final
cross-server report in the AI_Tools_Benchmarking repo
(`docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md` §6.1).

## Get Models with MTP

### Qwen 3.8 Flash Next

hf download hf://unsloth/Qwen3.8-Flash-Next-GGUF/MTP/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf --local-dir /home/fedora/models/Unsloth/Q3.8FN/mtp/
hf download unsloth/Qwen3.8-Flash-Next-GGUF --include "Q8_0/*" --max-workers 1 --local-dir /home/fedora/models/Unsloth/Q3.8FN/
hf download unsloth/Qwen3.8-Flash-Next-GGUF --include "UD-Q4_K_XL/*" --max-workers 1 --local-dir /home/fedora/models/Unsloth/Q3.8FN/

# Qwen4-35B-A3B

hf download hf://unsloth/Qwen4-35B-A3B-GGUF/MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf --local-dir /home/fedora/models/Unsloth/Qwen4-35B-A3B/
hf download hf://unsloth/Qwen4-35B-A3B-GGUF/UD-Q8_K_XL/Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf --max-workers 1 --local-dir /home/fedora/models/Unsloth/Qwen4-35B-A3B/
hf download hf://unsloth/Qwen4-35B-A3B-GGUF/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --max-workers 1 --local-dir /home/fedora/models/Unsloth/Qwen4-35B-A3B/

hf download hf://unsloth/Qwen4-35B-A3B-GGUF/Q8_0/Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf --max-workers 1 --local-dir /home/fedora/models/Unsloth/Qwen4-35B-A3B/

### mmproj file for vision support

hf download unsloth/Qwen3.8-Flash-Next-GGUF mmproj-BF16.gguf --local-dir /home/fedora/models/Unsloth/Q3.8FN/

## Test run and Bench a model

Note (2026-11-30): the bench runs recorded below pass `--mtp-model` without
`--speculative mtp`. In `gufo bench` only `--speculative` selects the draft
backend (default `none`, gufo `src/cli/bench/bench.cpp`), so every recorded
`tg128` below is autoregressive, not MTP. The `pp` numbers stay valid:
prefill uses no drafts and no sampling. See "Corrected benchmark runs"
below for the commands that measure MTP.

### Q8_0 setup - TOO BIG

```bash
hf download hf://unsloth/Qwen3.8-Flash-Next-GGUF/MTP/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf --local-dir /home/fedora/models/Unsloth/Q3.8FN/mtp/
hf download unsloth/Qwen3.8-Flash-Next-GGUF --include "Q8_0/*" --max-workers 1 --local-dir /home/fedora/models/Unsloth/Q3.8FN/

MODEL=/home/fedora/models/Unsloth/Q3.8FN/Q8_0/Qwen3.8-Flash-Next-Q8_0-00001-of-00006.gguf
MTP=/home/fedora/models/Unsloth/Q3.8FN/mtp/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf

time ./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" --top-k 30 --top-p 0.9 --temperature 0.40 --repetitions 3

/home/fedora/git/gufo/result/bin/gufo serve llm \
  --port 7777 \
  --model $MODEL \
  --speculative mtp \
  --mtp-model "$MTP" \
  --context 65536 \
  --temperature 0.40 \
  --top-p 0.90 \
  --top-k 30

time ./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" --top-k 30 --top-p 0.9 --temperature 0.40 --repetitions 3
bash

### Q4_K_XL

MODEL=/home/fedora/models/Unsloth/Q3.8FN/UD-Q4_K_XL/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf
MTP=/home/fedora/models/Unsloth/Q3.8FN/mtp/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf

/home/fedora/git/gufo/result/bin/gufo serve \
  --port 7777 \
  --model "$MODEL" \
  --mtp-model "$MTP" \
  --speculative mtp \
  --context 260000 \
  --think on \
  --reasoning-effort high \
  --top-k 30 \
  --top-p 0.90 \
  --temperature 0.40

./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" --top-k 30 --top-p 0.9 --temperature 0.40 --repetitions 3
time ./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP"  --repetitions 3
```

`./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" --top-k 30 --top-p 0.9 --temperature 0.45 --repetitions 3 --enable-yarn --n-prompt 30000 --n-depth 500000`

#### Debug/deploy temps

/home/fedora/git/gufo/result/bin/gufo serve \
  --port 7777 \
  --model $MODEL \
  --speculative mtp \
  --mtp-model "$MTP" \
  --context 260000 \
  --think on \
  --reasoning-effort high \
  --temperature 0.20 \
  --top-p 0.95 \
  --top-k 20

./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" --top-k 20 --top-p 0.95 --temperature 0.2 --repetitions 3

  ,___,   gufo development
  (◉,◉)   Fast LLM & DiT inference · gfx1151
Model loaded in 39342 ms (success).

| model                            |       size | backend    |               test |                   t/s |
| -------------------------------- | ---------- | ---------- | ------------------ | --------------------- |
| Qwen3.8 Flash Next               | 103.69 GiB | ROCm (HIP) |             pp2048 |        2000.26 ± 2.32 |
| Qwen3.8 Flash Next               | 103.69 GiB | ROCm (HIP) |              tg128 |          30.14 ± 0.18 |

### Corrected benchmark runs (2026-11-30)

Stop the running server first. `gufo bench` loads its own copy of the model
(about 104 GiB) and does not fit beside a running server.

Autoregressive baseline (no draft model):

    MODEL=/home/fedora/models/Unsloth/Q3.8FN/UD-Q4_K_XL/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf
    MTP=/home/fedora/models/Unsloth/Q3.8FN/mtp/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf

    ./result/bin/gufo bench -m "$MODEL" -p 2048 -n 128 -r 3

MTP (adds the flag the runs above were missing):

    ./result/bin/gufo bench -m "$MODEL" --speculative mtp --mtp-model "$MTP" -p 2048 -n 128 -r 3

Deep-context prefill (draft- and sampling-independent, so the recorded
numbers above stay valid as prefill measurements):

    ./result/bin/gufo bench -m "$MODEL" -p 30000 -d 120000 -r 3
    ./result/bin/gufo bench -m "$MODEL" -p 30000 -d 230000 -r 3

Upstream reference, single user (gufo
`docs/internal/models/qwen3.8-flash-next/BENCHMARKS.md`): AR 28.24 t/s,
MTP mixed 35.74 t/s, MTP on repetitive text up to 116.5 t/s.

Recorded 2026-11-30 (gufo development 9ed257a, REPS=3, logs
`~/gufo-bench-2026-11-30/`, full write-up in [GUFO Bench Results
2026-11-30](<GUFO Bench Results 2026-11-30.md>)):

| test | AR t/s | MTP t/s |
| ---- | ------ | ------- |
| tg128 | 32.47 ± 0.09 | 70.86 ± 0.14 |
| pp2048 | 1990.42 ± 5.38 | 1928.70 ± 1.78 |
| pp30000 @ d120000 | 1824.21 ± 0.37 | prefill is draft-independent |
| pp30000 @ d230000 | 1611.74 ± 1.74 | prefill is draft-independent |

### Bench Help (recaptured 2026-11-30, gufo development build 93a1d23)

MODEL=/home/fedora/models/Unsloth/Q3.8FN/UD-Q4_K_XL/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf
MTP=/home/fedora/models/Unsloth/Q3.8FN/mtp/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf

./result/bin/gufo bench --model "$MODEL" --mtp-model "$MTP" \
--top-k 30 --top-p 0.9 --temperature 0.45 --repetitions 3

Benchmark prompt processing (pp) and token generation (tg) throughput.

Model:
  -m, --model <PATH>         Path to GGUF model file (required)
      --enable-yarn          Flash-Next: YaRN, required when depth + prompt or generation exceeds the native 262144

Workload:
  -p, --n-prompt <n,n,...>   Prompt token lengths to benchmark (default: 2048)
  -n, --n-gen <n,n,...>      Generation token counts to benchmark (default: 128)
  -d, --n-depth <n,n,...>    Prefix context lengths to benchmark (default: 0)
  -c, --concurrency <n,n,...> DS4 simultaneous requests, 1..8 (default: 1); pp is aggregate, tg per user
  -r, --repetitions <N>      Number of repetitions per measurement (default: 1)
      --validate-prefill <N> Validate prefill logits against reference for N tokens (default: 0 = disabled)

Speculative:
      --speculative <none|mtp|dflash2|dspark> Speculative decoding backend (default: none)
      --mtp-model <PATH>     Path to GGUF model containing MTP draft weights
      --dflash-model <PATH>  Path to GGUF model containing DFlash draft weights
      --draft-policy <POLICY> Deprecated and ignored: each model sets its draft length
      --dspark-model <PATH>  Path to GGUF model containing DSpark support weights
      --draft-tokens <N>     Deprecated and ignored: each model sets its draft length
      --min-draft-tokens <N> Deprecated and ignored: each model sets its draft length

Sampling:
      --temperature <T>      Randomness scale; 0.0 selects greedy argmax (default: 0.0)
      --top-k <K>            Keep only the K highest-logit tokens (default: 0 = disabled)
      --top-p <P>            Keep the smallest token set whose cumulative probability reaches P (default: 1.0 = disabled)
      --min-p <P>            Keep tokens with probability at least P times the best token (default: 0.0 = disabled)
      --min-keep <N>         Minimum candidates retained by enabled sampling filters (default: 0)
      --seed <N>             RNG seed for reproducible generation (default: -1 = random)
      --repeat-penalty <N>   Multiplicative penalty for recently used tokens (default: 1.0 = disabled)
      --repeat-last-n <N>    Trailing token window used by repetition penalties (default: 64; 0 = disabled)
      --frequency-penalty <N> Penalty multiplied by each token's generated occurrence count (default: 0.0 = disabled)
      --presence-penalty <N> One-time penalty for tokens already generated in this response (default: 0.0 = disabled)

General:
  -v, --verbose              Print detailed timing, latency breakdown, and tok/s metrics
  -h, --help                 Print help

## Run the model with GUFO (with vision)

### Run GUFO UD-Q4_K_XL quant from Unsloth USE THIS

Q3.8FN from HF, new quant UD-Q4_K_XL: [text](https://huggingface.co/unsloth/Qwen3.8-Flash-Next-GGUF/tree/main/UD-Q4_K_XL)

98.4gb loaded. 110gb or so with 200k+ context in one session. Either need to be careful about sessions, run a slightly smaller quant, or only use one session if yarn up to about 500k context. need to test limits without killing RAM.

MODEL=/home/fedora/models/Unsloth/Q3.8FN/UD-Q4_K_XL/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf
MTP=/home/fedora/models/Unsloth/Q3.8FN/mtp/mtp-Qwen3.8-Flash-Next-shared-Q8_0.gguf
MMPROJ=/home/fedora/models/Unsloth/Q3.8FN/mmproj-BF16.gguf

/home/fedora/git/gufo/result/bin/gufo serve llm --model "$MODEL" --mmproj "$MMPROJ" \
  --speculative mtp --mtp-model "$MTP" --enable-yarn --context 512288 \
  --think on --reasoning-effort high --reasoning-budget 4096 \
  --host 0.0.0.0 --port 7777

- Best-performing config measured on this host (2026-11-30, gufo
development 9ed257a, [GUFO Bench Results
2026-11-30](<GUFO Bench Results 2026-11-30.md>)). `--speculative mtp`
lifts tg128 from 32.47 t/s to 70.86 t/s; sampling flags change
throughput by less than the error bars. `--context 262144` is the
model's native maximum and needs no YaRN. Above 262144 requires
`--enable-yarn`; prefill at 230k depth still runs above 1600 t/s.

- `--reasoning-effort high` is set once for the server. Effort is rendered
  into the prompt, so changing it mid-conversation forces a full
  re-prefill (gufo `docs/server.md`: "Keep the effort the same across a
  conversation"). The model default is `xhigh`; `high` shortens thinking
  on agent turns while keeping quality on hard ones.

#### No thinking

/home/fedora/git/gufo/result/bin/gufo serve llm --model "$MODEL" --mmproj "$MMPROJ" \
  --speculative mtp --mtp-model "$MTP" --context 262144 \
  --think off \
  --host 0.0.0.0 --port 7777

Sampling flags omitted again: with `--think off` the server applies the
non-thinking preset (temperature 0.7, top-p 0.8, top-k 20, presence
penalty 1.5). Never share one sampling block between the two modes; the
presets differ on purpose (same Qwen guide, checked 2026-11-30).

### Serve Help (recaptured 2026-11-30, gufo development build 93a1d23)

Start the OpenAI/Anthropic-compatible text LLM HTTP server.

Model:
  -m, --model <PATH>         Path to GGUF model file (required)
      --mmproj <PATH>        Qwen BF16 vision sidecar (auto-discovered beside model)
      --served-model-name <ID> Model identifier exposed by the OpenAI API (repeatable; the first is primary)
  -c, --context <N>          Context tokens per session (default: 0 = model native context)
      --enable-yarn          Flash-Next: YaRN for --context above the native 262144; each session stays native until it holds more than 262144 tokens

Sampling Defaults:
  -n, --max-tokens <N>       Default new-token limit (default: -1 = until EOS or context full)
  -t, --temperature <T>      Randomness scale; 0 selects greedy (default: model/thinking preset)
      --top-k <K>            Highest-logit token limit; 0 disables (default: model preset)
      --top-p <P>            Cumulative probability cutoff (default: model/thinking preset)
      --min-p <P>            Keep tokens with probability at least P times the best token (default: model preset, otherwise 0.0 = disabled)
      --min-keep <N>         Minimum candidates retained by enabled sampling filters (default: model preset, otherwise 0)
  -s, --seed <N>             RNG seed for reproducible generation (default: -1 = random)
      --repeat-penalty <N>   Multiplicative penalty for recently used tokens (default: model preset, otherwise 1.0 = disabled)
      --repeat-last-n <N>    Trailing token window used by repetition penalties (default: model preset, otherwise 64; 0 = disabled)
      --frequency-penalty <N> Penalty multiplied by each token's generated occurrence count (default: model preset, otherwise 0.0 = disabled)
      --presence-penalty <N> Generated-token presence penalty (default: model/thinking preset)

Reasoning Defaults:
      --think <MODE>         Default reasoning mode: on, off, or auto (default: model)
      --reasoning-effort <LEVEL> Default effort: auto, minimal, low, medium, high, xhigh, or max
      --preserve-thinking <MODE> Replay prior reasoning: on, off, or auto
      --reasoning-budget <N> Reasoning tokens before </think> is forced: -1 unlimited, 0 none (default: -1)

Speculative:
      --speculative <MODE>   HTTP draft backend: dspark, dflash2, mtp, or off
      --dflash-model <PATH>  Path to Qwen DFlash2 GGUF file
      --draft-policy <POLICY> Deprecated and ignored: each model sets its draft length
      --dspark-model <PATH>  Path to DeepSeek V4 Flash DSpark support GGUF file
      --mtp-model <PATH>     Path to the Qwen MTP draft GGUF (Qwen3.8-Flash-Next: the mtp-...-shared-*.gguf sidecar)
  -d, --draft-tokens <N>     Deprecated and ignored: each model sets its draft length
      --min-draft-tokens <N> Deprecated and ignored: each model sets its draft length

Scheduling:
      --prefill-chunk <N>    Deprecated and ignored: prompts beside decoders are split by layers
      --max-pending <N>      Maximum queued generation requests; 0 rejects when every session is busy (default: 16)
      --max-pending-per-client <N> Maximum queued requests per client IP (default: --max-pending)
      --request-timeout-ms <MS> Queue plus generation timeout; 0 disables it (default: 0)
      --stall-timeout-ms <MS> Exit as device_lost when generation makes no progress for this long; at least 60000, 0 disables it (default: 0)
      --max-output-bytes <N> Maximum generated bytes per request (default: 1048576)
      --max-buffered-output-bytes <N> Maximum queued stream bytes per request (default: 65536)
      --max-buffered-output-total <N> Maximum queued stream bytes across requests (default: 262144)

Cache:
      --cache-ram-bytes <N|off> Retained RAM-cache byte budget (default: 0 = auto: half of free RAM, at most 32 GiB; explicit values may use free RAM minus 4 GiB). off keeps no RAM checkpoints and commits no cache memory; sessions still reuse their own live state, and --cache-disk still works (Qwen and Flash-Next then use up to 512 MiB of backing for disk captures)
      --cache-disk <DIR>     Opt-in restart-safe continuation cache directory (Flash-Next: owned by one process)
      --cache-disk-bytes <N> Retained disk-cache byte budget (default: 8589934592)
      --cache-disk-staging-bytes <N> Flash-Next: pinned disk transfer buffer allocated at startup within the RAM ceiling, not a checkpoint size limit (default: 0 = 8 MiB). Other models: RAM limit for queued snapshots and each disk read (default: 0 = auto, at most the disk budget and 1/8 available RAM)

Logging:
      --log-progress         Log live prefill and decode progress (needs --log-level=info or debug)
      --trace <PATH>         Append text request bodies, rendered prompts, generated text and replies to PATH as JSON Lines; the file holds client content
      --log-level <LEVEL>    Log verbosity: error, warn, info or debug (default: info)
  -v, --verbose              Shorthand for --log-level=debug

Server:
  -i, --host <IP>            Bind address
  -p, --port <N>             Port to listen on
  -j, --sessions <N>         Preallocated GPU request sessions
      --max-connections <N>  Maximum simultaneous HTTP connections
      --max-request-bytes <N> Maximum HTTP request body bytes

General:
  -h, --help                 Print help

## Run Qwen3.8-27B beside Flash-Next (2026-12-02)

The 27B is the utility model on this host: it loads in about 11 s, takes
a fraction of the memory, and answers well for its size. GUFO serves it
with the DFlash2 draft. MTP stays Flash-Next only.

### Install and serve

gufo installs the quant, the DFlash2 draft, and the vision sidecar into
`~/.local/share/gufo/models/qwen27-q4/`:

    ~/git/gufo/result/bin/gufo model install qwen27-q4

MODEL27=$HOME/.local/share/gufo/models/qwen27-q4/Qwen3.8-27B-UD-Q4_K_XL.gguf
DRAFT27=$HOME/.local/share/gufo/models/qwen27-q4/Qwen3.8-27B-DFlash2-Q4_K_M.gguf

Stop the Flash-Next server first (SIGTERM, never kill -9). Best measured
serving config (2026-12-02, gufo development 9ed257a):

    ~/git/gufo/result/bin/gufo serve llm --model "$MODEL27" \
      --speculative dflash2 --dflash-model "$DRAFT27" \
      --sessions 4 --context 32768 \
      --think on --reasoning-effort high --reasoning-budget 4096 \
      --host 0.0.0.0 --port 7777

`--sessions 4` matters: one session serialises concurrent requests, and
four sessions turn concurrency from a loss into a win (see the numbers
below). The load reports "Q5_K mixed" for the UD-Q4_K_XL file; that is
the engine's own tensor-family naming, not a wrong file.

### Memory at full context

The GGUF native context is 262144 (`qwen35.context_length`, freq_base
1e7, no rope-scale fields; checked with
`scripts/gufo/gguf_rope_meta.py`). A probe at `--context 262144`
`--sessions 1` loads in 10.7 s and takes 33516 MiB on the GPU device
with 16384 MiB of state reserved; the host keeps about 89 GiB free
(logs `~/git/bench/ctx-probe-2026-12-02/`). Flash-Next restore after
the probe takes 91808 MiB and leaves about 33 GiB, so both orders are
safe on 128 GiB.

### YaRN does not apply to the 27B

`--enable-yarn` exists only for Flash-Next and DS4. The qwen family
(27B) has no YaRN path in gufo, and the runner rejects a HTTP context
above the loaded model context. The earlier "133760 cap" note was
wrong: nothing in the GGUF or in gufo produces it. The model already
serves its native 262144 without scaling. Extending past 262144 would
need llama.cpp-style rope scaling, which gufo does not implement.

### Serving matrix versus Lemonade (2026-12-02)

coding-suite-v1 (8 realistic code/tool/doc cases, suite hash 3fe4db9e),
greedy, 256 max tokens, zero cache hits, same host, same build
fingerprint. Per-request decode t/s; aggregate out t/s for loaded runs:

| concurrency | GUFO decode | GUFO agg | Lemonade decode | Lemonade agg |
| ----------- | ----------- | -------- | --------------- | ------------ |
| 1 | 33.2 | 33.2 | 23.6 | 23.6 |
| 2 | — | 38.2 | — | 19.2 |
| 4 | — | 44.7 | — | 19.4 |

GUFO wins every cell: 1.41x decode and 1.42x prefill (418 vs 294 t/s)
at C=1, and 2.3x aggregate at C=4, where GUFO queues 7 ms and
Lemonade (parallel=1) serialises. TTFT at C=1 is 1633 ms. Draft
acceptance is 0.52 (GUFO) against 0.63 (Lemonade): Lemonade accepts
more drafts but decodes slower per token.

Determinism at temperature 0: GUFO returned byte-identical completions
on 8/8 cases across three repetitions. Lemonade was nondeterministic
on 6/8 (2-3 distinct completion hashes per case) and stable only on
doc-qa. GUFO at C=2 matches its own C=1 output on 0.75 of cases, so
batch shape moves GUFO output slightly; C=1 is the reproducible
setting.

### Benchmark tooling for this loop

The scripts live in `scripts/gufo/` here and deploy to
`~/git/bench/` on fedora-llm with `deploy_bench.ps1`:

- `host_state.sh` — read-only: who holds the GPU, what is served on
  7777, which bench drivers run. Exit 0 means idle.
- `run_matrix_seq.sh` — full GUFO/Lemonade matrix driver; restores
  Flash-Next on exit.
- `bench_any.sh` — suite bench against any OpenAI endpoint without the
  model guard, for troubleshooting windows.
- `bench_27b_matrix.sh` — one runtime leg; `compare_matrix.py` joins
  artifacts (needs `--reference` to pick the anchor).
- `probe_27b_context.sh CTX` — memory probe at a chosen context,
  restores Flash-Next on exit.

## Qwen4-35B-A3B baseline

Confirm the three downloads exist before starting:

- MTP: `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf`
- Q8_0: `Q8_0/Qwen4-35B-A3B-Q8_0-00001-of-00002.gguf`
- UD-Q4_K_XL: `UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf`

Deploy the bench tools from Windows:

    powershell -File scripts\gufo\deploy_bench.ps1

Stop the current GUFO server with SIGTERM. Never use `kill -9` for a GUFO
GPU workload.

Run the matched Q8 and UD-Q4_K_XL baselines on the Fedora host:

    bash ~/git/bench/bench_qwen4.sh

The script records three repetitions of autoregressive and MTP decoding at
2048 prompt tokens and 128 generated tokens. Repetition 3 is a candidate
baseline. The script also checks that the MTP sidecar and selected quant
exist before it loads a model.

The run reports through its log and creates the baseline directory under
`~/git/bench/qwen4-35b-a3b-YYYY-MM-DD/`. The baseline report is one file:
`docs/GUFO/Qwen4-35B-A3B Report.md`.

Coding tuning starts only after both quant baselines complete:

1. Run the existing realistic coding suite with the GUFO endpoint profile.
2. Compare C=1, C=2, and C=4 throughput, TTFT, queue time, MTP acceptance,
   and completion equality.
3. Change one setting at a time: session count, context size, thinking mode,
   reasoning effort, and budget.
4. Retain the Q4/Q8 comparison and the best coding configuration in the report.

The baseline ran twice on 2026-12-04 and the numbers are in the final
cross-server report in the AI_Tools_Benchmarking repo
(`docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md` §6.1). What the driver does, in
order: capability probe per file, basic baseline, depth sweep, MTP acceptance,
context probes, then Flash-Next restore. The acceptance phase serves each quant
with MTP and generates 512 tokens from one coding prompt at temperature 0, so
the `draft_accepted` and `draft_proposed` counters in the serve log mean
something — the one-token probes elsewhere always log 0.

Before a repeat run, check the host and review a finished run with the read-only
scripts:

    bash ~/git/bench/check_host_state.sh   # servers, files, disk, memory
    bash ~/git/bench/review_run.sh         # verdicts, counters, binary revision

Things to know:

- **The Orca abliterated mixes cannot load.** They quantise the expert tensors
  as `iq1_s` and `iq3_s`, which the Qwen4 kernels have no decoder for. GUFO
  reports that as `unsupported model architecture`, which is misleading.
- **`gufo bench` and the port 7777 server are mutually exclusive.** The driver
  stops the server and restores Flash-Next on exit, including on failure.
- **Trust the acceptance phase over the bench MTP column.** Measured 2026-12-04:
  acceptance is equal across the quants (Q8 63.6%, Q4 64.9%) because both use
  the one published Q8_0 draft head, and served decode follows the cheaper
  forward pass (Q4 103.4 t/s, Q8 89.5 t/s). The `gufo bench` tg128 MTP rows
  invert that order and are a measurement artefact.
- Both runs write to the same date-stamped directory, so a second run overwrites
  the first. Copy the artifacts off the host between runs if both are needed.

## Additional decoding methods

Test MTP first. The llama.cpp reference runtime also provides n-gram,
n-gram-map, n-gram-mod, and n-gram-cache speculative modes. These modes need a
Lemonade or llama.cpp cross-runtime window to measure. GUFO does not expose
these modes in `gufo bench` or `gufo serve llm` in the current source.
Use MTP, DFlash2, or DSpark only for their matching model architecture.

The full option analysis and source list are in the final cross-server report
in the AI_Tools_Benchmarking repo
(`docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md` §6.1).
