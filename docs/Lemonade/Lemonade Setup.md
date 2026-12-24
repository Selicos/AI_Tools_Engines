# Set up and run Lemonade Server on Strix Halo and Fedora-LLM

author: Sean Pomeroy
last modified: 2026-11-30

Install the Lemonade server (`lemond`) on fedora-llm (Ryzen AI Max+ 395,
128 GB, Fedora 44), run it as a systemd service, and confirm it answers.
This document covers the server only. Loading a model is a separate
document: see
[inkling-2-mini-strix-halo-lemonade-fedora-setup.md](inkling-2-mini-strix-halo-lemonade-fedora-setup.md)
for the Inkling 2 Mini walkthrough, including the Gufo backend option.

```mermaid
flowchart LR
    CLI[lemonade CLI] -->|HTTP| LEMOND[lemond :13305]
    LEMOND -->|subprocess| BE[backend: llamacpp / gufo / ...]
    PROM[Prometheus :9091] -->|scrape /metrics 2s| LEMOND
```

## Notes and Tips

- Run commands on fedora-llm as `fedora` unless a line starts with `sudo`.
- **The default port is 13305, not 8080.** `defaults.json` in the Lemonade
  source ships `"port": 13305` and `"host": "localhost"`. The monitoring
  bundle (now in the `AI_Tools_Dashboard` repo) scrapes `127.0.0.1:13305` to match.
- **`lemond` binds to localhost by default.** LAN and Tailscale clients need
  `lemonade config set host=0.0.0.0` plus the firewall rule in section 4.
  Leave it on localhost if only local clients connect.
- **The RPM owns `lemond.service`.** Do not hand-write a unit for it. The
  package installs a system unit (user `lemonade`) and a per-user unit.
  Pick one owner, as with `run-halogen.sh` and the Halogen quadlet.
- **Use the user unit when models live under `$HOME`.** The system unit runs
  as `lemonade` with `ProtectHome=yes` and cannot read your model files.
- **GPU memory is shared.** GUFO on 7777 and `lms.service` hold most of the
  128 GB. Stop them before loading a large model through Lemonade. See the
  port map in `../Grafana/Grafana Setup Fedora.md`.
- **Verified against the Lemonade source at tag v2026.46.2.** If a command
  here fails after an update, re-check `lemonade --help` and
  `docs/api` in the upstream repo before changing this document.

## 1. Prerequisites

ROCm must already be installed on the host. The repository's
[Fedora LLM Server Setup GENERIC.md](../Fedora/Fedora%20LLM%20Server%20Setup%20GENERIC.md)
is the source of truth for the AMD ROCm repository and package steps.
Verify the stack is present:

```bash
rocminfo | grep -E "Name:|Marketing Name:"
sudo usermod -aG render,video $USER
```

Log out and back in after changing group membership.

## 2. Install from the COPR repository

Fedora packages come from the `abn/lemonade` Copr. There is no supported
direct RPM download from the GitHub releases page.

```bash
sudo dnf copr enable -y abn/lemonade
sudo dnf install -y lemonade-server
lemonade --version
```

Add the desktop application later with `sudo dnf install -y lemonade` if
wanted. The server alone is enough for this document.

## 3. Run the service

The RPM provides two units. Choose one.

Per-user unit. Models under `$HOME` stay readable, and the config lives in
`~/.config/lemonade/config.json`:

```bash
systemctl --user enable --now lemond
systemctl --user status lemond --no-pager
```

Enable linger so the user unit survives logout:

```bash
sudo loginctl enable-linger $USER
```

System unit. Runs as the `lemonade` user. Models must live where that user
can read them, for example `/var/lib/lemonade/models`:

```bash
sudo systemctl enable --now lemond
sudo systemctl status lemond --no-pager
```

Server settings (port, host, models directory) live in `config.json`, not
in the unit file. Change them with the CLI:

```bash
lemonade config set port=13305
lemonade config get port
```

Restart after a config change:

```bash
systemctl --user restart lemond
```

## 4. Firewall

Skip this section while `lemond` binds to localhost. To serve the LAN and
Tailscale, follow the same pattern used for the monitoring stack:

```bash
sudo semanage port -a -t http_port_t -p tcp 13305
sudo firewall-cmd --permanent --zone=FedoraWorkstation --add-port=13305/tcp
sudo firewall-cmd --reload
```

Set `host=0.0.0.0` (section 3 notes) or the service still answers only on
loopback.

## 5. Verify the server

```bash
curl -s http://127.0.0.1:13305/v1/health
curl -s http://127.0.0.1:13305/metrics | head
lemonade status
```

`/v1/health` reports server state and loaded models. `/metrics` is the
Prometheus endpoint the monitoring bundle scrapes. With no model loaded
both still answer; the Lemonade Prometheus target shows `up` once the
server runs.

To stop the server cleanly outside systemd:

```bash
curl -X POST http://127.0.0.1:13305/internal/shutdown
```

## 6. API endpoints

Paths verified against `docs/api` in the Lemonade repository. There is no
`/health`, `/system-info`, `/api/messages`, or `/chat/completions` without
the `/v1` prefix.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/v1/health` | Server status and loaded models |
| GET | `/v1/models` | List the server's models |
| POST | `/v1/chat/completions` | OpenAI-compatible chat |
| POST | `/v1/messages` | Anthropic-compatible messages |
| GET | `/v1/system-info` | Host hardware and backend support |
| GET | `/metrics` | Prometheus metrics |
| POST | `/mcp` | Model Context Protocol gateway |
| POST | `/internal/shutdown` | Unload models and stop the server |

The full reference is bundled with the running server at `/v1/docs`.

## 7. CLI reference

Verified against the CLI parser at v2026.46.2.

- `lemonade list` — list models. Add `--downloaded` for local models only.
- `lemonade pull <model_id>` — download a model.
- `lemonade load <model_id>` — load a model. Options are `--save-options`
  and `--pinned` only. There is no `--yes` or `--gpu` on `load`.
- `lemonade status` — server status and loaded models.
- `lemonade logs` — open server logs in the web UI.
- `lemonade backends` — list recipes and backends. Install one with
  `lemonade backends install llamacpp:rocm`.
- `lemonade scan` — scan for network beacons.

`lemonade launch` starts an agent with a model. It does not start the
server. The server is `lemond`, started by systemd.

## 8. Monitoring

The monitoring bundle (moved to the `AI_Tools_Dashboard` repo,
`grafana/prometheus/`) already carries a Lemonade job. It scrapes
`127.0.0.1:13305/metrics` every 2s and has a matching dashboard. Deploy it
with the rest of the bundle:

```bash
cd ~/Grafana && sudo bash install-staging.sh && sudo bash verify-deploy.sh
```

See [Grafana Setup Fedora.md](../Grafana/Grafana%20Setup%20Fedora.md) and
the bundle gate `python3 check-bundle.py` in that folder.

## Base URLs

- [Lemonade Server Website](https://lemonade-server.ai/)
- [AMD Developer Playbook](https://developer.amd.com/playbooks/lemonade-getting-started/)
- [Lemonade for Local AI Technical Article](https://www.amd.com/en/developer/resources/technical-articles/2026/lemonade-for-local-ai.html)
