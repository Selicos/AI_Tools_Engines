# Parity review — Engines copies vs AI_Tooling `4193ea9`

Date: 2026-12-30. Card 1 of `AI_Tools_Benchmarking/docs/plans/2026-12-30-family-cleanup-plan.md`.
Baseline: AI_Tooling commit `4193ea9` (the copy source recorded in
`docs/MANIFEST.md`). Method: byte comparison of each Engines copy against the
blob at `4193ea9:<path>` (git `rev-parse` + `cat-file --batch`, byte-exact, no
text-pipeline normalization), then CRLF-normalized comparison to classify
line-ending-only differences.

## Result

**17 files compared. 11 byte diffs: 3 content, 8 line-ending-only. 6 identical.**
This matches the Q2 expected counts in plan §0 (11 byte diffs — 3 content,
8 line-ending-only). No discrepancy.

## Table

| File | Diff class | Canonical direction | Evidence |
| --- | --- | --- | --- |
| `docs/Basalt/Basalt on Windows.md` | line-ending-only | n/a (no content drift) | Byte diff vs `4193ea9`; CRLF-normalized texts equal |
| `docs/Basalt/Basalt-Ada-Bright.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/Basalt/Chat-Request-Hygiene.md` | **content** | **Engines canonical** (plan §3: v0.11.0 updates are newer) | Engines copy updates the runtime note from v0.10.0 to v0.11.0 on Forge (since 2026-12-25); 3 insertions, 2 deletions vs baseline |
| `docs/Basalt/Forge-5070ti-Final-Results.md` | identical | n/a | Byte-identical to `4193ea9` |
| `docs/Basalt/Forge-5070ti-Strata-Basalt-Test-Prep.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/Basalt/Run-Index.md` | **content** | **Engines canonical** (plan §3: v0.11.0 updates are newer) | Engines copy adds the "Update 2026-12-25 — Forge engine is now v0.11.0" section (10 insertions, 0 deletions vs baseline); cites Deployment `docs/findings/run-2026-12-25-forge-basalt-v0.11.0.md` |
| `docs/GUFO/GUFO Setup Fedora.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/GUFO/inkling-2-mini-strix-halo-gufo-fedora-setup.md` | identical | n/a | Byte-identical to `4193ea9` |
| `docs/Halogen/Halogen-Setup-Simplified.md` | **content** | **AI_Tooling canonical** (plan §3: link rewrites are recorded intentional divergences in the Engines MANIFEST) | Engines copy rewrites `../../scripts/halogen/halogen.env` and `../Runtimes/Cross_Runtime_Benchmarks.md` links to plain text (those paths do not exist in this repo); 3 insertions, 2 deletions vs baseline; MANIFEST row records this as intentional |
| `docs/Lemonade/inkling-2-mini-strix-halo-lemonade-fedora-setup.md` | identical | n/a | Byte-identical to `4193ea9` |
| `docs/Lemonade/Lemonade Setup.md` | identical | n/a | Byte-identical to `4193ea9` |
| `docs/llama.cpp/llama.cpp_generated_run.sh` | identical | n/a | Byte-identical to `4193ea9` (LF enforced) |
| `docs/llama.cpp/llama.cpp_generated_setup.sh` | identical | n/a | Byte-identical to `4193ea9` (LF enforced) |
| `docs/Model_Choice/Model_Setup_Report.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/Model_Choice/PLAN.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/Serving/plans/2026-12-16-boot-automation.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |
| `docs/VLLM/Vllm_Setup.md` | line-ending-only | n/a | Byte diff; CRLF-normalized texts equal |

## Canonical-direction summary (interface contract for cards 3 and 7)

- **Engines canonical:** `docs/Basalt/Chat-Request-Hygiene.md`,
  `docs/Basalt/Run-Index.md` — the Engines v0.11.0 updates (2026-12-25) are
  newer than the frozen baseline; card 3 mirrors them to the AI_Tooling
  originals per the drift rule.
- **AI_Tooling canonical:** `docs/Halogen/Halogen-Setup-Simplified.md` — the
  Engines link rewrites are recorded intentional divergences in the Engines
  MANIFEST; the AI_Tooling original keeps its links.
- The 8 line-ending-only diffs are not content drift (plan §9) and need no
  reconciliation.

## Verify (re-run 2026-12-30)

Re-ran the byte comparison after writing this record. Measured:
`total-diffs=11 line-ending-only=8 content=3 identical=6` — matches the
counts above and the Q2 expectation. Verify script:
`%TEMP%\parity_card1_verify.ps1` (byte-exact via `git rev-parse` +
`git cat-file --batch`; deleted after the run per scratch hygiene).

No file outside `docs/findings/` was modified. No git write commands were run.
