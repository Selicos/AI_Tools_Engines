# MANIFEST — file ownership map

Every engine doc in this repo is a **copy** (mode=copied) of an AI_Tooling
original. Drift rule: a fix to a copied file belongs in **both** repos until
Sean retires the AI_Tooling originals (then rows flip to mode=moved).

Source baseline: AI_Tooling commit `4193ea9`, copied 2026-12-23.

| This repo | Source (AI_Tooling) | Mode | Note |
| --- | --- | --- | --- |
| `docs/Basalt/Basalt on Windows.md` | `docs/Basalt/Basalt on Windows.md` | copied | |
| `docs/Basalt/Basalt-Ada-Bright.md` | `docs/Basalt/Basalt-Ada-Bright.md` | copied | Bright = Windows 10 main desktop (RTX 4070 SUPER); the NAS is a separate machine |
| `docs/Basalt/Chat-Request-Hygiene.md` | `docs/Basalt/Chat-Request-Hygiene.md` | copied | |
| `docs/Basalt/Forge-5070ti-Final-Results.md` | `docs/Basalt/Forge-5070ti-Final-Results.md` | copied | bench-territory — flagged for Sean |
| `docs/Basalt/Forge-5070ti-Strata-Basalt-Test-Prep.md` | `docs/Basalt/Forge-5070ti-Strata-Basalt-Test-Prep.md` | copied | bench-territory — flagged for Sean |
| `docs/Basalt/Run-Index.md` | `docs/Basalt/Run-Index.md` | copied | |
| `docs/GUFO/GUFO Setup Fedora.md` | `docs/GUFO/GUFO Setup Fedora.md` | copied | |
| `docs/GUFO/inkling-2-mini-strix-halo-gufo-fedora-setup.md` | `docs/GUFO/inkling-2-mini-strix-halo-gufo-fedora-setup.md` | copied | |
| `docs/Halogen/Halogen-Setup-Simplified.md` | `docs/Halogen/Halogen-Setup-Simplified.md` | copied | linked from AI_Tooling README. **Intentional divergence:** its `../Runtimes/` and `../../scripts/halogen/` links were rewritten to plain text here (those paths do not exist in this repo); the AI_Tooling original keeps its links |
| `docs/Lemonade/inkling-2-mini-strix-halo-lemonade-fedora-setup.md` | `docs/Lemonade/inkling-2-mini-strix-halo-lemonade-fedora-setup.md` | copied | |
| `docs/Lemonade/Lemonade Setup.md` | `docs/Lemonade/Lemonade Setup.md` | copied | linked from AI_Tools_Dashboard monitoring-requirements.md |
| `docs/llama.cpp/llama.cpp_generated_run.sh` | `docs/llama.cpp/llama.cpp_generated_run.sh` | copied | LF enforced |
| `docs/llama.cpp/llama.cpp_generated_setup.sh` | `docs/llama.cpp/llama.cpp_generated_setup.sh` | copied | LF enforced |
| `docs/Model_Choice/Model_Setup_Report.md` | `docs/Model_Choice/Model_Setup_Report.md` | copied | |
| `docs/Model_Choice/PLAN.md` | `docs/Model_Choice/PLAN.md` | copied | |
| `docs/Serving/plans/2026-12-16-boot-automation.md` | `docs/Serving/plans/2026-12-16-boot-automation.md` | copied | cites a `Boot-Automation.md` that does not exist in either repo — known stale cite |
| `docs/VLLM/Vllm_Setup.md` | `docs/VLLM/Vllm_Setup.md` | copied | |

## Deliberately not copied

| AI_Tooling file | Why |
| --- | --- |
| `docs/Runtimes/Cross_Runtime_Benchmarks.md` | Benchmark report; canonical copy owned by AI_Tools_Benchmarking `docs/benchmarks/supporting/` |

## Skeleton (not copied — generated 2026-12-23)

`.gitattributes`, `.editorconfig`, `.gitignore`, `README.md`, `AGENTS.md`,
`CHANGELOG.md`, `CONTRIBUTING.md`, `LICENSE`, `.vscode/{settings,extensions,
tasks}.json`, `config/README.md`, `scripts/README.md`, `tools/README.md`,
`docs/{STATE.md, MANIFEST.md, plans/.gitkeep, findings/.gitkeep}`.
