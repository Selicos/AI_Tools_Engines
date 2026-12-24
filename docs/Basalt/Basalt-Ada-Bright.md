# Basalt-Ada on Bright — pointer

Author: Sean (drafted with Copilot) · Last modified: 2026-12-19

## Notes and Tips

- This is a pointer, not a setup guide. The full record lives in the
  benchmarking repo: `AI_Tools_Benchmarking/docs/basalt-ada/Basalt-Ada-Setup.md`
  and `AI_Tools_Benchmarking/docs/benchmarks/results/Bright-Ada-Basalt-Qwen4.md`.
  The fleet summary is §2 of
  `AI_Tools_Benchmarking/docs/benchmarks/results/Cross-Server-Report-2026-12-18.md`.
- Bright is the Windows box: RTX 4070 SUPER 12 GB (sm_89 Ada), 32 GB RAM.

## Current state (owner decision 2026-12-19)

- Engine: Basalt-Ada fork v0.8.0-ada.2, at
  `C:\GIT\Basalt-ada\basalt-v0.8.0-ada.2-windows-x64`.
- Model: `D:\LLM\Models\basalt\Qwen4-35B-A3B-NVFP4.basalt` (NVFP4 pack).
- Serve config: int8 KV, dflash2 drafter with spec off, ple-io direct,
  1 slot, 256K context, port 8080.
- **No boot service by design.** Bright starts manually via
  `qwen4-bright.ps1` in the Basalt-Ada folder. Do not add a Bright boot unit
  to `scripts/boot-automation/` or to the Ansible fleet plan.
