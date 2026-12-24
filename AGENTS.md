# AGENTS.md — AI_Tools_Engines

Read this before changing anything here. Read `docs/STATE.md` second; it
supersedes plans and README on any conflict.

## What this repo is

The engine layer for the local AI fleet: setup, configuration, and
management docs (and helper scripts) for each inference engine — Basalt,
GUFO, Halogen, Lemonade, llama.cpp, vLLM, plus model-choice and serving
plans.

## Status caveat (2026-12-23)

The engine docs here are **copies** of `AI_Tooling/docs/` content; the
originals remain in AI_Tooling with live links pointing at them. Edit policy
until retirement is decided: a fix belongs in both repos, and MANIFEST.md
tracks the pairing. Do not delete or rewrite the AI_Tooling originals.

## Hard rules

1. **No Git write commands.** No add, commit, push, merge, branch, or
   checkout. Read-only `status`, `diff`, `log`, `show` are fine. Report the
   changed file list; the human commits.
2. **Copies stay copies.** Editing a copied doc without the matching
   AI_Tooling edit breaks the drift rule in `docs/MANIFEST.md`.
3. **Linux-bound files are LF.** `.gitattributes` enforces it; do not churn
   line endings as a side effect of an unrelated edit.
4. **Ship scripts as files.** Write to `$env:TEMP`, strip CRLF, `scp`,
   validate with `bash -n` on the host, then run. Inline multi-line bash over
   ssh gets mangled by PowerShell every time.
5. **Never `kill -9` a GPU workload.** SIGTERM only.
6. **No secrets in the repo.** Hosts hold credentials; `config/` holds
   examples only.
7. **Scratch goes to `$env:TEMP`**, never the repo. Delete it in the session
   that made it.

## Verifying a change

- Any change touching a live host: describe the pre-state check you ran and
  the post-state check that proves it. "It looks right" is not a result.
- Doc edits that change a number: the number gets a source command and a
  date, or it is labelled assumed.

## Conventions

- Docs quote numbers, paths, and versions as claims: name the command that
  produces them and the date.
- Run logs and completion records go in `docs/findings/`, named
  `run-<YYYY-MM-DD>-<stage>.md` and `chunk-<X>-done.md` (plan-authoring
  conventions).
