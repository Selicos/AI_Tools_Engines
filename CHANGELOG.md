# Changelog

All notable changes to this repo are documented here.
Format follows Keep a Changelog; versions follow Semantic Versioning.

## [Unreleased]

### Added

- Repo scaffolded 2026-12-23 with the AI_Tools_* family skeleton:
  `.gitattributes`, `.editorconfig`, `.gitignore`, README, AGENTS,
  CONTRIBUTING, MIT LICENSE, `docs/` (STATE.md, MANIFEST.md, plans/,
  findings/), `scripts/`, `tools/`, `config/`, `.vscode/`.
- 17 engine docs copied from `AI_Tooling/docs/` (Basalt 6, GUFO 2, Halogen 1,
  Lemonade 2, llama.cpp 2, Model_Choice 2, Serving/plans 1, VLLM 1).
  `Runtimes/Cross_Runtime_Benchmarks.md` was deliberately excluded —
  AI_Tools_Benchmarking owns the canonical copy.
- `docs/MANIFEST.md` — copy register with source paths and drift rule.
- `docs/STATE.md` — live-facts entry point.
- Updated the Basalt v0.12.0 cutover state across `docs/Basalt/`, `docs/STATE.md`,
  and `docs/MANIFEST.md`, with matching AI_Tooling twins (2026-12-30).

### Notes

- Originals remain in AI_Tooling (its README, Wiki, and scripts link into
  them); this repo's copies must not diverge without a matching edit there.
- Not yet registered as a destination in the llm-tools deploy manifest —
  that is a component-scope decision, not a repo-registry one.
