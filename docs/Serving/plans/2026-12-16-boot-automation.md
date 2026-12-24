# Boot Automation for Halo and Forge

## Notes and Tips

This plan makes the chosen model/engine start automatically when each host boots,
keeps it up while it is supposed to be running, and gives a per-host cheat-sheet of
stop/start/status commands on SSH login.

Chosen setup of record (decided 2026-12-16):

- **Halo** (`fedora@fedora-llm`): Halogen serving Qwen3.8-Flash-Next on :8791,
  plus halogen-ui (:8790) and lemond (:13305). Managed as one set.
- **Forge** (`sean@forge`): Basalt serving Qwen4-35B-A3B NVFP4 on :8000. Basalt
  only at boot. Strata stays manual because Forge has one 16 GB GPU and only one
  35B engine can be resident at a time.

Key policy the user set: **once a service is started, keep it up.** A crash or an
unexpected exit restarts it. A normal `systemctl stop` is respected and stays
stopped. This is `Restart=always` with a stop that is not forced with `kill -9`.

Two host facts that shape the plan (both verified live 2026-12-16):

- Halo already boots Halogen through a user quadlet and has linger on. Halo work
  is mostly cleanup and verification, not creation.
- Forge has no boot automation and linger is off. Basalt runs as a loose `nohup`.
  Forge `sudo` needs a password, so the agent cannot open the firewall; Basalt is
  reachable over Tailscale without a firewall change.

The plan is written so a second agent (qwen4 on Forge) can finish the Forge half.
The Windows side only writes files and stages them; the host side runs them.

## Steps

### 1. Draft the unit and script sources in AI_Tooling

Create a folder `scripts/boot-automation/` with:

- `units/halogen.container` — copy of the live Halo quadlet (image 0.23.3,
  `qwen38-flash-next-v2.hgn`, CTX 262144, KV_POOL_POSITIONS 1048576, KV_SLOTS 3,
  sampling temp 0.45 / top_p 0.90 / top_k 30 / presence 0.10, port 8791). Change
  only the restart policy: `Restart=always`, `RestartSec=15`, keep
  `TimeoutStopSec=90`, and drop the low `StartLimitBurst=2` so a long-lived
  service is not rate-limited into a dead state. Everything else byte-identical.
- `units/halogen-ui.service` — copy of the live unit (port 8790, `PartOf=halogen`,
  `After=halogen`). Keep as-is; it already follows halogen.
- `units/lemond.service` — a small override note only. lemond is a system-packaged
  user unit; the setup script just runs `systemctl --user enable lemond`. Do not
  copy or shadow the packaged unit.
- `units/basalt.service` — new. `Type=simple`, runs the Basalt serve directly (not
  through the nohup wrapper), `ExecStart` matching the live command: engine
  `~/basalt/bin/basalt serve ~/models/basalt/Qwen4-35B-A3B-NVFP4.basalt --host
  0.0.0.0 --kv int8 --max-context 262144 --ple-io ram --vision dynamic --port
  8000`. `Restart=always`, `RestartSec=15`, `TimeoutStopSec=120` (large model,
  give it time to shut down cleanly), `StartLimitIntervalSec=0` so it keeps trying.
  Add a guard (step 3).
- `llms-help.sh` — the cheat-sheet printer (step 4).
- `setup_boot.sh` — the idempotent installer (step 2).
- `deploy_boot.ps1` — Windows staging helper (step 6).

Each source file is the single owner of its content. The setup script copies them
into place; it does not inline their text.

### 2. Write `setup_boot.sh` (idempotent, per-host)

One script, takes a host role argument (`halo` or `forge`) or auto-detects by
hostname. For each host it:

1. Ensures linger is on: `loginctl enable-linger $USER` (Halo already on; Forge
   needs it). Report before and after.
2. Creates `~/.config/containers/systemd/` and `~/.config/systemd/user/` if absent.
3. Copies the needed unit files from a staged directory into place. Before
   overwriting an existing unit, save a timestamped `.bak-<stamp>` beside it.
4. Halo cleanup: remove the stale `halogen-thinking.container` quadlet (old 0.19.0
   GGUF config) and `systemctl --user daemon-reload`. Confirm the live `halogen`
   container is untouched.
5. Runs `systemctl --user daemon-reload` then `--user enable` the units, then
   `--user start` any that are not already active. Never restart a healthy running
   service unless its unit file actually changed.
6. Installs `llms-help` into `~/.local/bin/` and adds one guarded line to
   `~/.bashrc` that prints the cheat-sheet on interactive login (idempotent: only
   add if the marker comment is absent).
7. Prints a summary of what changed and what was already correct.

Safety rules baked in: `set -euo pipefail`; every write guarded by a diff check;
no `kill -9`; a `--dry-run` mode that prints intended actions and changes nothing
(this satisfies the dry-run-before-apply rule for provisioning).

### 3. Add the GPU/port contention guard

Each serve unit must not start a second engine when the GPU or port is already
taken. Implement as a small pre-start check the unit calls:

- Basalt (`forge`): before ExecStart, if `ss -ltn` shows :8000 in use by another
  process, or `nvidia-smi` shows a compute app holding most of the card, exit 0
  with a clear journal line "port 8000 busy, skipping" rather than crash-looping.
- Halogen (`halo`): the quadlet already owns :8791; the guard is that the setup
  script refuses to enable a second Halogen owner (the old `run-halogen.sh` path
  and the thinking unit are the competing owners to remove).

Prefer a tiny `basalt-guard.sh` wrapper (checks, then `exec`s the real serve) over
cramming shell into `ExecStartPre`, so the logic is testable on its own.

### 4. Write the SSH cheat-sheet (`llms-help`)

A script that prints, for the host it runs on, the exact commands to inspect and
control each service. Content differs per host:

- Halo: `systemctl --user status|stop|start|restart halogen halogen-ui lemond`;
  `journalctl --user -u halogen -f`; `podman ps`; health `curl 127.0.0.1:8791/health`.
- Forge: `systemctl --user status|stop|start|restart basalt`;
  `journalctl --user -u basalt -f`; health `curl 127.0.0.1:8000/health`;
  note that Strata is manual (`strata launch --stop`, presets list).

Print it on login via a single `~/.bashrc` line guarded by a marker comment and an
interactive-shell check, so non-interactive scp/ssh calls are not polluted. Also
callable directly as `llms-help`.

### 5. Verify on each host after install

- Halo: `systemctl --user is-active halogen halogen-ui lemond` all active;
  `curl 127.0.0.1:8791/health` ok; `loginctl show-user fedora -p Linger` = yes;
  stale thinking unit gone.
- Forge: after enabling, `systemctl --user is-active basalt` active;
  `curl 127.0.0.1:8000/health` shows `loaded:true`; `loginctl show-user sean -p
  Linger` = yes; the old nohup Basalt process is stopped first so the port is free.
- Reboot test is the real proof but is destructive to a live serve; mark it as a
  manual step for the user, not automated here.

### 6. Windows staging helper `deploy_boot.ps1`

Small PowerShell that copies the drafted files to the target host over `scp`
(after CRLF strip), then ssh-runs `setup_boot.sh`. Parameters: `-Host forge|halo`,
`-DryRun`. Follows the safe-ssh-exec pattern: write file locally, normalize CRLF,
`scp`, then `ssh -o BatchMode=yes`. It does not embed multi-line bash inline.

### 7. Documentation updates (do these alongside, not last)

- New runbook `docs/Serving/Boot-Automation.md`: what starts on each host, the
  restart policy, how to stop/start/inspect, the guard behaviour, and the reboot
  caveat.
- Update `docs/Halogen/Halogen-Setup-Simplified.md`: point the boot section at the
  managed set and the new restart policy; note the thinking unit was removed.
- Update `.github/instructions/environment-facts.instructions.md`: Forge port 8000
  (Basalt) added to the Forge port table; correct the Forge SSH alias to
  `sean@forge`; note Basalt boot service and that 8000 is open on Tailscale, not
  the LAN firewall zone.
- Update `docs/copilot/README.md` and `docs/opencode/opencode_setup.md` only if
  they describe how the serves are started (they now start at boot).

## Relevant files

- `scripts/boot-automation/setup_boot.sh` — idempotent installer, per-host.
- `scripts/boot-automation/deploy_boot.ps1` — Windows stage-and-run.
- `scripts/boot-automation/units/halogen.container` — Halo quadlet twin (restart=always).
- `scripts/boot-automation/units/halogen-ui.service` — Halo UI twin.
- `scripts/boot-automation/units/basalt.service` — new Forge Basalt unit.
- `scripts/boot-automation/units/basalt-guard.sh` — port/GPU guard wrapper.
- `scripts/boot-automation/llms-help.sh` — per-host cheat-sheet printer.
- `docs/Serving/Boot-Automation.md` — the runbook (new).
- `docs/Halogen/Halogen-Setup-Simplified.md` — boot section update.
- `.github/instructions/environment-facts.instructions.md` — Forge port + SSH alias.

## Verification

Proves the plan was followed:

- `setup_boot.sh --dry-run` on each host lists intended changes and touches nothing.
- After apply: the step-5 checks pass on both hosts.
- `llms-help` prints the right per-host commands; a plain `scp` to the host is not
  broken by the login banner (non-interactive guard works).
- Docs edits match the live units (ports, restart policy, removed thinking unit).

NOT verified by these checks:

- Actual reboot survival (destructive; left to the user).
- LAN reachability of Forge :8000 without Tailscale (needs sudo firewall change the
  agent cannot make).
- That Basalt's `--host 0.0.0.0` bind survives under systemd exactly as under nohup
  (the live nohup proves the flag works; the unit form is untested until applied).

## Decisions

- **Basalt only on Forge at boot.** One 16 GB GPU cannot hold two 35B engines;
  booting both would OOM/crash (this host already crashed on a Q8 512K attempt).
- **`Restart=always`, not `on-failure`.** User wants "leave up all the time if
  started". A clean `systemctl stop` still stays stopped because systemd records
  the explicit stop.
- **`StartLimitIntervalSec=0` on Basalt.** A big model may fail a few times at boot
  (disk, network); we want it to keep retrying, not be locked out.
- **Guard instead of blind start.** Prevents a second engine fighting for the GPU or
  port and turning a boot into a crash loop.
- **Reuse the live Halo quadlet verbatim** except restart policy. It is proven
  (24h uptime); rewriting it risks regression.
- **lemond enabled, not re-authored.** It is a packaged user unit; shadowing it
  invites drift.

## Out of scope

- Opening the Forge LAN firewall for :8000 (needs sudo password; Tailscale covers it).
- Strata boot automation on Forge (stays manual for bench control).
- Bright (Windows) — not a Linux boot-service target here.
- Reboot testing.

## Further considerations

- If both Basalt and Strata must be reachable from one place, a small switch script
  that stops one and starts the other is safer than booting both.
- Consider a `systemd` path unit or timer to re-probe and start Basalt if the guard
  skipped it at boot but the GPU freed later.
- If Halogen ever needs the Qwen4 `.hgn` too, it is a second quadlet on a different
  port, not a change to this one.
