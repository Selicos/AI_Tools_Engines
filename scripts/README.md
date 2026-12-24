# Scripts

Engine helper scripts. Call scripts as `bash script.sh`, never
`./script.sh` — `scp` from Windows clears the exec bit.

Every script states three things: its pre-change check, its change, and its
post-change verify. A re-run must be a no-op.

| Script | Runs where | Purpose |
| --- | --- | --- |
| *(none yet)* | | |

Note: the engine *setup* scripts (`fetch-halogen-native.sh`,
`Model_choice/setup_*.sh`) live in AI_Tooling and are being copied to
AI_Tools_Deployment by the companion chat — they are host-setup scope, not
engine scope.
