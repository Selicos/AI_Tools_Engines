# Halogen Qwen 3.8 Flash Next setup

Author: Sean · Last modified: 2026-12-15

Target: AMD Ryzen AI Max+ 395 (Strix Halo), 128 GB RAM, Fedora, Podman.
Run as `fedora` unless a line starts with `sudo`. Every size below is for
this host; do not copy them to a smaller machine.

Two files serve this model. The engine's own `.hgn` checkpoint is the default
here. The unsloth GGUF is the fallback in section 3b.

## Notes and Tips

- **Native on local NVMe only.** The `ngram` lookup table is read through the
  page cache and never held in RAM. On a NAS mount a page fault during decode
  stalls the stream. Keep `~/models/halogen` on the NVMe volume.
- **The native draft head needs no variable.** With `v2` or `ht43` the engine
  reads `qwen38-flash-next-drafter-r2-ht4.hgn` beside the checkpoint on its own.
  `HALOGEN_MTP_HEAD` is GGUF-only. A missing head fails silently: the engine
  falls back to the head baked into `v2` and reads a few percent slow.
- **`KV_SLOTS` differs per file.** The native checkpoint serves up to four slots. The
  K-quant GGUF must serve one because of issue #172, an empty reply on
  overlapping requests. Upstream closed it as not planned on 2026-11-03 and
  named the native checkpoint and `UD-IQ4_XS` as the clean files. Do not raise
  the GGUF to four without a fresh repro. The Halo host runs `KV_SLOTS=3` on the
  1048576 pool (3 × 262144 = 786432, one slot of reserve); four is the ceiling,
  not a requirement. Raise or lower to taste as long as `pool >= slots × ctx`.
- **The pool must scale with the slots.** Four slots at a one-context pool still
  queue for room. The native launch uses `HALOGEN_KV_POOL_POSITIONS=131072`
  (4 × 32768).
- **`tokenizer-fn`, not `tokenizer`.** `~/models/halogen/tokenizer/` belongs to
  Qwen4. The Flash-Next tokenizer is a different file and goes to
  `tokenizer-fn/`.
- **The image is pinned.** `0.23.3` covers Flash-Next, 27B and Qwen4. `0.23.4`
  adds Qwen4 multi-session only, so the Flash-Next engine is unchanged. Stay on
  `0.23.3` while the baseline numbers are live.

## TOC

1. [Prereqs](#1-prereqs)
2. [Create the directories](#2-create-the-directories)
3. [Download the model files](#3-download-the-model-files)
4. [Custom params command](#4-custom-params-command)
5. [Stop and start](#5-stop-and-start)
6. [Set up to run at boot](#6-set-up-to-run-at-boot)
7. [Activate the service](#7-activate-the-service)
8. [Allow Firewall](#8-allow-firewall)
9. [Two serve configs and the toggle](#9-two-serve-configs-and-the-toggle)
10. [Live web monitor (halogen-ui)](#10-live-web-monitor-halogen-ui)

## 1. Prereqs

sudo dnf install -y podman curl jq btop
sudo dnf install -y pipx
pipx install huggingface_hub
hf version

## 2. Create the directories

```bash
# Native checkpoint and repacks (Qwen4, 27B, Flash-Next native).
mkdir -p /home/fedora/models/halogen
# GGUF extras: the engine MTP head, vision tower and flat tokenizer.
mkdir -p /home/fedora/halogen
```

## 3. Download the model files

### 3a. Native checkpoint (default)

Use the fetch script. It is idempotent, checks the free space before it starts,
verifies each file is a real engine file, and moves the tokenizer to
`tokenizer-fn/` so it cannot overwrite Qwen4's.

```bash
bash scripts/halogen/fetch-halogen-native.sh
```

The script needs about 111 GiB and lands these in `~/models/halogen` (sizes
from the Hugging Face API, checked 2026-12-14):

```
qwen38-flash-next-v2.hgn                62.11 GiB  the checkpoint
qwen38-flash-next-ngram.hgn             47.68 GiB  lookup table, paged, not resident
qwen38-flash-next-drafter-r2-ht4.hgn     1.39 GiB  draft head, image 0.20.7 on
tokenizer-fn/                                      flat tokenizer
```

Confirm it loaded with one container start and no GPU battery:

```bash
DRY=1 MODEL=fn-native bash ~/git/bench/bench-halogen-serving.sh
```

### 3b. GGUF trunk (fallback)

The GGUF is already on disk. This engine needs three files beside it. Use the
other fetch script; it does not download the native set.

```bash
bash scripts/halogen/fetch-halogen-extras.sh
```

That is the same as:

```bash
hf download peonist-ai/halogen-qwen3.8-flash-next \
  --include "qwen38-flash-next-mtp.hgn" \
  --include "qwen38-flash-next-vision.hgn" \
  --include "tokenizer/*" \
  --local-dir /home/fedora/halogen
```

The server needs a FLAT tokenizer directory. A Hugging Face cache snapshot is
symlinks into a sibling `blobs/` and dangles inside a container.
`fetch-halogen-extras.sh` materialises them for you.

### 3c. Other families

Qwen4 35B A3B serves from its own checkpoint. The old launch notes were
folded into the benchmarking repo's final report and deleted
(`AI_Tools_Benchmarking/docs/benchmarks/results/Final-Cross-Server-Report-2026-12-16.md`).

```bash
hf download peonist-ai/halogen-qwen4-35b-a3b-ht4 --local-dir ~/models/halogen
```

## 4. Custom params command

Native checkpoint, four conversations at once. There is no
`HALOGEN_MTP_HEAD` here: the engine finds the draft head beside the checkpoint.

```bash
podman run --rm -d --name halogen-test \
-p 8791:8791 \
--device /dev/kfd --device /dev/dri --group-add keep-groups \
--ipc=host --ulimit memlock=-1:-1 \
-v /home/fedora/models/halogen:/models:ro \
-e HALOGEN_CHECKPOINT=/models/qwen38-flash-next-v2.hgn \
-e HALOGEN_TOKENIZER=/models/tokenizer-fn \
-e HALOGEN_API_PORT=8791 \
-e HALOGEN_CTX=262144 \
-e HALOGEN_KV_POOL_POSITIONS=1048576 \
-e HALOGEN_MAX_TOK=16384 \
-e HALOGEN_KV_SLOTS=4 \
-e HALOGEN_ENABLE_THINKING=false \
-e HALOGEN_TEMPERATURE=0.45 \
-e HALOGEN_TOP_P=0.90 \
-e HALOGEN_TOP_K=30 \
-e HALOGEN_PRESENCE_PENALTY=0.10 \
ghcr.io/peonist-ai/halogen-flash-server:0.23.3
```

`1048576` is the pool ceiling and needs `HALOGEN_MAX_TOK=16384`. It costs about
37 GB with this checkpoint (upstream `docs/FLAGS.md`, checked 2026-12-14). Read
the startup line: if the pool does not fit, halve it to `524288` and set
`HALOGEN_KV_SLOTS=2`.

GGUF fallback. Same port and sampling, different files and one slot.

```bash
podman run --rm -d --name halogen-test \
-p 8791:8791 \
--device /dev/kfd --device /dev/dri --group-add keep-groups \
--ipc=host --ulimit memlock=-1:-1 \
-v /home/fedora/models/unsloth/Qwen3.8-Flash-Next/UD-Q4_K_XL:/models:ro \
-v /home/fedora/halogen:/staging:ro \
-e HALOGEN_CHECKPOINT=/models/Qwen3.8-Flash-Next-UD-Q4_K_XL-00001-of-00004.gguf \
-e HALOGEN_MTP_HEAD=/staging/qwen38-flash-next-mtp.hgn \
-e HALOGEN_TOKENIZER=/staging/tokenizer \
-e HALOGEN_API_PORT=8791 \
-e HALOGEN_CTX=262144 \
-e HALOGEN_KV_POOL_POSITIONS=262144 \
-e HALOGEN_MAX_TOK=16384 \
-e HALOGEN_KV_SLOTS=1 \
-e HALOGEN_ENABLE_THINKING=false \
-e HALOGEN_TEMPERATURE=0.45 \
-e HALOGEN_TOP_P=0.90 \
-e HALOGEN_TOP_K=30 \
-e HALOGEN_PRESENCE_PENALTY=0.10 \
-e HALOGEN_VISION_TOWER=/staging/qwen38-flash-next-vision.hgn \
ghcr.io/peonist-ai/halogen-flash-server:0.23.3
```

The GGUF holds about 78-80 GiB of weights once repacked, so its pool starts at
one context. See the "Sizing memory" note in
`scripts/halogen/halogen.env` in AI_Tooling before
raising either value.

## 5. Stop and start

```bash
podman stop -t 60 halogen     # or: bash stop-halogen.sh
```

```bash
podman start halogen
podman logs -f halogen
```

`podman start` reuses the settings the container was created with. It does not
re-read `halogen.env`. After any edit to a value, use:

```bash
bash run-halogen.sh --recreate
```

Once the boot service (step 6) is enabled, stop using these commands. The
service owns the container then; use `systemctl --user stop|start halogen`.

## 6. Set up to run at boot

Create the container file (no sudo — this is your user's config):

```bash
mkdir -p ~/.config/containers/systemd
nano ~/.config/containers/systemd/halogen.container
```

```container
[Unit]
Description=Halogen Flash server (Qwen3.8-Flash-Next, native checkpoint)
# Keep retrying rather than locking out after a couple of boot failures: a big
# unified-memory model can fail transiently (device busy, page cache cold).
StartLimitIntervalSec=0

[Container]
Image=ghcr.io/peonist-ai/halogen-flash-server:0.23.3
ContainerName=halogen
PublishPort=8791:8791

AddDevice=/dev/kfd
AddDevice=/dev/dri

PodmanArgs=--group-add keep-groups --ipc=host --ulimit memlock=-1:-1

Volume=/home/fedora/models/halogen:/models:ro

Environment=HALOGEN_CHECKPOINT=/models/qwen38-flash-next-v2.hgn
Environment=HALOGEN_TOKENIZER=/models/tokenizer-fn
Environment=HALOGEN_API_PORT=8791

Environment=HALOGEN_CTX=262144
Environment=HALOGEN_KV_POOL_POSITIONS=1048576
Environment=HALOGEN_MAX_TOK=16384
Environment=HALOGEN_KV_SLOTS=3

Environment=HALOGEN_ENABLE_THINKING=false

Environment=HALOGEN_TEMPERATURE=0.45
Environment=HALOGEN_TOP_P=0.90
Environment=HALOGEN_TOP_K=30
Environment=HALOGEN_PRESENCE_PENALTY=0.10

[Service]
# Leave it up once started: restart on any exit. A clean `systemctl stop` still
# stays stopped, because systemd records the explicit stop.
Restart=always
RestartSec=15

# The engine needs a clean shutdown; systemd's default is shorter than the
# 60 s the stop script uses.
TimeoutStopSec=90

[Install]
WantedBy=default.target
```

To keep the unit on the GGUF instead, replace the two `Volume` lines and the
checkpoint block with the values in the GGUF command in section 4: mount the
quant directory at `/models` and `~/halogen` at `/staging`, set
`HALOGEN_MTP_HEAD`, `HALOGEN_TOKENIZER=/staging/tokenizer`,
`HALOGEN_KV_POOL_POSITIONS=262144` and `HALOGEN_KV_SLOTS=1`.

## 7. Activate the service

```bash
systemctl --user daemon-reload
systemctl --user start halogen
curl -s http://localhost:8791/health | jq '.version, .engine.responds'
systemctl --user enable halogen
loginctl enable-linger fedora        # without this, nothing starts until you log in
```

Confirm it survives a reboot. After `sudo reboot`, from another machine and
before logging in:

```bash
loginctl show-user fedora --property=Linger    # should say yes
curl -s http://<fedora-host>:8791/health | jq .version
```

If it fails until you log in, move the same file to
`/etc/containers/systemd/halogen.container` (runs as root, no linger needed;
manage with plain `systemctl`, inspect with `sudo podman ps`).

## 8. Allow Firewall

```bash
LAN=10.0.0.0/24          # set this to your LAN subnet
ZONE=FedoraWorkstation

sudo firewall-cmd --permanent --zone="$ZONE" \
  --add-rich-rule="rule family=\"ipv4\" source address=\"$LAN\" port port=\"8791\" protocol=\"tcp\" accept"
sudo firewall-cmd --permanent --zone="$ZONE" \
  --add-rich-rule="rule family=\"ipv4\" source address=\"100.64.0.0/10\" port port=\"8791\" protocol=\"tcp\" accept"
sudo firewall-cmd --reload
```

## Benchmark

Quick check against the running server, from the halogen-flash-server repo:

```bash
python3 ./tools/halogen-bench.py \
  --api http://127.0.0.1:8791 \
  -p 8192,32768 \
  -n 128 \
  -d serial,mtp \
  -r 4 \
  --effort low
```

The full comparison battery (twin of `scripts/gufo/bench_compare.sh`) is
`scripts/halogen/bench-halogen.sh`, staged at `~/git/bench/` on
fedora-llm. It runs the image's own `sweep` and `bench` modes in
throwaway containers — engine plus front end, one model load per run,
same memory layout as the serving unit — so it needs the GPU to itself:
stop the gufo server first, and the script refuses while any gufo
process exists.

```bash
bash ~/git/bench/bench-halogen.sh                     # core battery, image 0.23.3
bash ~/git/bench/bench-halogen.sh --image 0.21.0      # same battery, older tag
```

The serving rows are a different script. `halo_cycle.sh` runs the baseline
matrix, and `MODEL=fn-native` on `bench-halogen-serving.sh` runs the native row
alone. See Cross-Runtime Benchmarks in AI_Tools_Benchmarking
(`docs/benchmarks/supporting/Cross_Runtime_Benchmarks.md`).

Maps to the GUFO rows in [GUFO Bench Results 2026-11-30](<https://github.com/Selicos/AI_Tools_Benchmarking/blob/main/docs/benchmarks/results/GUFO%20Bench%20Results%202026-11-30.md>):
`sweep-serial-mtp` vs gufo default/mtp (tg128, pp2048), `sweep-deep` vs
the deep-prefill rows, `bench-serving` adds the per-prompt-shape decode
and the byte-identity gate gufo has no twin for. Logs land in
`~/halogen-bench-<date>/`. Two reading rules from the tool itself:
prefill sizes run largest-first (each prompt is a prefix of the next, so
ascending order reads high off the cache), and tg is a mean over the ten
eval prompt shapes — code and proofs run ~2x prose, so quote the mean
with the set named.

## 9. Two serve configs and the toggle

Halo carries two Halogen serve configs for Flash-Next. Both want the whole
GPU, so **only one is enabled at a time**. Each has its own port and model id
so client configs never collide (8792 is the Qwen4 unit's port).

| Config | Unit | Container | Model file | KV slots | Port | Model id |
|--------|------|-----------|------------|----------|------|----------|
| GGUF trunk | `halogen.container` | `halogen` | `UD-Q4_K_XL` GGUF | 1 (#172) | 8791 | `halogen-qwen3.8-flash-next` |
| Native checkpoint | `halogen-fn.container` | `halogen-fn` | `qwen38-flash-next-v2.hgn` | 4 | 8793 | `halogen-qwen3.8-flash-next-native` |

Both serve the model's full native context: `HALOGEN_CTX=262144` (256k).

Firewall for the native config's port, same pattern as section 8:

```bash
LAN=10.0.0.0/24          # set this to your LAN subnet
ZONE=FedoraWorkstation

sudo firewall-cmd --permanent --zone="$ZONE" \
  --add-rich-rule="rule family=\"ipv4\" source address=\"$LAN\" port port=\"8793\" protocol=\"tcp\" accept"
sudo firewall-cmd --permanent --zone="$ZONE" \
  --add-rich-rule="rule family=\"ipv4\" source address=\"100.64.0.0/10\" port port=\"8793\" protocol=\"tcp\" accept"
sudo firewall-cmd --reload
```

Client config (VS Code, OpenAI-compatible clients) while the native config
is active:

| Setting | Value |
| --------- | ------- |
| Base URL | `http://fedora-llm:8793/v1` (or `http://10.0.0.99:8793/v1`) |
| Model | `halogen-qwen3.8-flash-next-native` |
| API key | none (the server runs without auth by default) |
| Context | 262144 (256k) |

The quadlet files live in the repo at `scripts/halogen/quadlets/` and are
installed to `~/.config/containers/systemd/`. The toggle script is
`scripts/halogen/toggle-halogen.sh`:

```bash
bash ~/git/bench/toggle-halogen.sh status   # which unit is enabled/running
bash ~/git/bench/toggle-halogen.sh fn       # switch to the native config
bash ~/git/bench/toggle-halogen.sh gguf     # switch back to the GGUF config
```

The toggle stops whatever is running, disables the old unit, enables and
starts the target, then prints the health-check commands. It refuses to
switch to a config whose files are missing.

After a switch, confirm before trusting it (the health script targets the
right port per config):

```bash
bash ~/git/bench/health-halogen.sh fn --smoke   # checks port 8793
curl -s http://localhost:8793/v1/models | jq -r '.data[0].id'
# expect: halogen-qwen3.8-flash-next-native
```

The health, logs and stop scripts take the same target argument:

```bash
bash ~/git/bench/logs-halogen.sh fn --follow
bash ~/git/bench/stop-halogen.sh fn
```

**Default:** the native config (`halogen-fn`) is the intended default once
confirmed ready. Until then, keep whichever unit is currently enabled and
flip only after a health check passes.

## 10. Live web monitor (halogen-ui)

[halogen-ui](https://github.com/bacarndiaye/halogen-ui) is a read-only live web
monitor for a running Halogen server: model state, per-request speed, prefill
progress, context and KV pool, prompt cache, GPU load / memory / temperature /
power, and the recent-request list. One static Rust binary, MIT, unofficial.
Deployed on Halo since 2026-12-15 at `http://fedora-llm:8790`.

Install the release binary (no build needed — the musl static binary runs
anywhere; the host has cargo but no rustup/musl target):

```bash
# From the releases page, e.g. v0.2.2:
# https://github.com/bacarndiaye/halogen-ui/releases
install -m 755 ~/downloads/halogen-ui ~/.local/bin/halogen-ui
```

Two user units make it follow Halogen. The log wrapper reads the halogen unit's
journal from its current activation onward (the user-unit form of the README's
journalctl example):

`~/.local/bin/halogen-ui-log.sh`:

```bash
#!/usr/bin/env bash
# Log source for halogen-ui: journal of the halogen.service user unit,
# from the current activation onward.
exec journalctl --user -u halogen.service -f -o short-unix \
  --since "$(systemctl --user show -p ActiveEnterTimestamp --value halogen.service)"
```

`~/.config/systemd/user/halogen-ui.service`:

```ini
[Unit]
Description=halogen-ui live monitor for the Halogen server
After=halogen.service
PartOf=halogen.service

[Service]
ExecStart=%h/.local/bin/halogen-ui --listen 0.0.0.0:8790 --halogen http://127.0.0.1:8791 --log-cmd %h/.local/bin/halogen-ui-log.sh
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=default.target
```

```bash
chmod 755 ~/.local/bin/halogen-ui-log.sh
systemctl --user daemon-reload
systemctl --user enable --now halogen-ui
curl -s http://127.0.0.1:8790/healthz   # ok
```

`PartOf=halogen.service` means stopping or restarting Halogen stops or restarts
the monitor with it; `WantedBy=default.target` plus linger brings both back at
boot. Note `PartOf` propagates stop/restart only, not start: a manual
`systemctl --user start halogen` does not start the monitor by itself. Point
`--halogen` at whichever config is live (8791 GGUF, 8793 native) and adjust the
wrapper's unit name to match. The firewall needs no new rule on Halo — the
FedoraWorkstation zone already accepts 1025-65535/tcp.
