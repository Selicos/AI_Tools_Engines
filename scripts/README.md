# Scripts

Engine helper scripts. Call scripts as `bash script.sh`, never
`./script.sh` — `scp` from Windows clears the exec bit.

Every script states three things: its pre-change check, its change, and its
post-change verify. A re-run must be a no-op.

| Script | Runs where | Purpose |
| --- | --- | --- |
| *(none yet)* | | |

Note: engine *setup* scripts are host-setup scope, not engine scope.
Settled disposition (2026-12-23): `fetch-halogen-native.sh` was copied to
AI_Tools_Deployment (`scripts/halogen/`) in the repo split;
`Model_choice/setup_3060.sh` and `setup_fleet.sh` stay in AI_Tooling by
design (see AI_Tools_Benchmarking's Halo baseline plan disposition
"Ignore, documented" and `Model_Setup_Report.md`).
