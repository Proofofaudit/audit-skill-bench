# ScaBench entries

Each solo skill ran alone, following its own README or skill instructions, one session per skill over all 3 cases. Solo skills
ran on the workflow default model, claude-opus-5.5. Per-case run times are in [scores.md](scores.md).

| Entry | Repository | Commit | Licence | Model | Run mode |
|---|---|---|---|---|---|
| pashov-solidity-auditor | [pashov/skills (solidity-auditor)](https://github.com/pashov/skills) | `eacfc09b365d2697b83355909d0300607e596ffc` | MIT | claude-opus-5.5 | filename mode on the scope list, 1 pass; the 12 specialty agents were run in sequence by one session |
| trailofbits | [trailofbits/skills](https://github.com/trailofbits/skills) | `149d7b21f4067765b82e67029730b42d228ef4b4` | CC BY-SA 4.0 | claude-opus-5.5 | secure-workflow-guide with entry-point and token-integration analyzers; Slither run; no fuzzing campaign (Echidna/Medusa not installed) |
| quillshield | [quillai-network/quillshield_skills](https://github.com/quillai-network/quillshield_skills) | `0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf` | MIT | claude-opus-5.5 | behavioral-state-analysis with the other plugins' checklists in one pass; PoCs written as sketches, not run |
| darknavy-contract-auditor | [DarkNavySecurity/web3-skills (contract-auditor)](https://github.com/DarkNavySecurity/web3-skills) | `2d00159558dd921d67fc90106a83557e963adf33` | MIT | claude-opus-5.5 | default mode (not deep); stages run by one session |
| ultrafuzz (reduced) | [monad-developers/ultrafuzz](https://github.com/monad-developers/ultrafuzz) | `093e3b19196ff9c75c9f3ca5641f0db7160c6360` | MIT | claude-opus-5.5 | reduced: the CLI orchestrator could not run (no agent CLI or API key), so one session followed the default topology's steps by hand |
| 0xsimao-ai | [0xsimao/0xsimao-ai](https://github.com/0xsimao/0xsimao-ai) | `3f81e5803174182a7db07eca87849d2b3d571113` | none stated | claude-opus-5.5 | the skill's sequential fallback: 12 lenses in sequence, no subagents |
| sc-auditor | [Archethect/sc-auditor](https://github.com/Archethect/sc-auditor) | `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8` | README: "All rights reserved" | claude-opus-5.5 | default workflow; MCP tools replaced by Slither CLI and Foundry; Foundry PoCs run |
| cdsecurity | [CDSecurity/cdsecurity-skills](https://github.com/CDSecurity/cdsecurity-skills) | `930cc41bf0baa36d46e7d49f7e9db20226869ddf` | MIT | claude-opus-5.5 | `audit-prep` (an audit-readiness checklist, not a bug finder), default pipeline; FAIL rows exported |
| auditmos | [auditmos/skills](https://github.com/auditmos/skills) | `c958b3abb0ce189d9f39a05caf94b5a5da655010` | MIT | claude-opus-5.5 | triggered skills applied by reading their checklists; PoCs not run |
| gebug-audit | [TarasBrilian/gebug-audit](https://github.com/TarasBrilian/gebug-audit) | `4069946bfddb215db4a153f6c6dabf28e865c646` | MIT | claude-opus-5.5 | `audit-only` mode: mainnet-fork PoCs and fuzzing skipped (no live RPC); Slither run |
| zeroskills | [zerocoolailabs/ZeroSkills](https://github.com/zerocoolailabs/ZeroSkills) | `026efbe622930d86a3d2c2a520523e89bd02ebf7` | none stated | claude-opus-5.5 | each detector's gates and probes applied in turn; no PoCs run |
| scv-scan | [kadenzipfel/scv-scan](https://github.com/kadenzipfel/scv-scan) | `114985581450cfed35c277831a065c6478e2c328` | none stated | claude-opus-5.5 | full |
| Proof of Audits | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | own methods only; Claude fallback validator, same-family skeptic; fuzzing at 300 runs per test instead of 2,000 |
| Proof of Audits + all skills | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | Proof of Audits plus the findings of the 12 solo skills above; Claude fallback validator, same-family skeptic; fuzzing at 300 runs per test instead of 2,000 |
| GPTScan | [GPTScan/GPTScan](https://github.com/GPTScan/GPTScan) | `29a174773bd526c32ab7d6a8c78a63870330ccc7` | AGPL-3.0 | - | unavailable: needs an OpenAI API key |

Per case, each solo skill folder holds the skill's own `report.md` and `findings.json` from this run. No skill's own
files are copied into this repo. The two Proof of Audits entries publish `findings.json` only (title, severity, file,
lines, description). Credits are blank until usage records are added. No Proof of Audits run time was recorded.
