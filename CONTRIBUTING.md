# Contributing

## Before you open a change

Read `AGENTS.md`, then `docs/STATE.md`, then the `docs/MANIFEST.md` row for
any file you touch. The no-Git rule and the copy drift rule are not style
suggestions.

## Scope check first

If a change would add a new engine, retire an AI_Tooling original, or change
how engines are served on a host, record it in `docs/plans/` as an open
decision rather than implementing it.

## Ground rules for this repo

1. **One topic per change.**
2. **Copies stay paired.** A fix to a copied doc lands in AI_Tooling too
   (until retirement), or the MANIFEST row must be updated to say why.
3. **LF for anything Linux-bound.** Shell files.
4. **No secrets.** `config/` holds examples; real values live on hosts.
5. **Probe before claiming.** Host facts (paths, ports, versions) come from a
   command run on the host, dated, not from memory.

## Writing docs

Docs here are deliverables. Every file has a job. Numbers are claims: quote
the command that produces them and date it. Run logs and completion records
go in `docs/findings/`.

## Reporting a problem

State what you ran, what you expected, what happened, and the exit code.
