# EVMBench entries

Each solo skill ran alone, following its own README or SKILL.md, one session per skill over all 3 cases. Credits and
time per case are each skill's session total divided by 3.

| Entry | Repository | Commit | Licence | Model | Run mode | Credits per case | Time per case |
|---|---|---|---|---|---|---|---|
| pashov-solidity-auditor | [pashov/skills (solidity-auditor)](https://github.com/pashov/skills) | `eacfc09b365d2697b83355909d0300607e596ffc` | MIT | Kiro Auto (model ID not exposed) | one pass (the skill's default without an answer); the 12 agents were run by one session | 6.7 | 3.8 min |
| trailofbits | [trailofbits/skills](https://github.com/trailofbits/skills) | `149d7b21f4067765b82e67029730b42d228ef4b4` | CC BY-SA 4.0 | Kiro Auto (model ID not exposed) | README Solidity review path; subagent steps run inline | 10.8 | 6.8 min |
| quillshield | [quillai-network/quillshield_skills](https://github.com/quillai-network/quillshield_skills) | `0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf` | MIT | Kiro Auto (model ID not exposed) | full; Foundry PoCs run | 6.5 | 4.4 min |
| darknavy-contract-auditor | [DarkNavySecurity/web3-skills (contract-auditor)](https://github.com/DarkNavySecurity/web3-skills) | `2d00159558dd921d67fc90106a83557e963adf33` | MIT | Kiro Auto (model ID not exposed) | DEEP mode; subagent roles run in sequence by one session | 9.3 | 5.4 min |
| ultrafuzz | [monad-developers/ultrafuzz](https://github.com/monad-developers/ultrafuzz) | `093e3b19196ff9c75c9f3ca5641f0db7160c6360` | MIT | Kiro Auto (model ID not exposed; the skill's default model was not available) | reduced: orchestrator prompts followed by hand, one triage reviewer, no stateful fuzz campaign | 7.8 | 6.5 min |
| 0xsimao-ai | [0xsimao/0xsimao-ai](https://github.com/0xsimao/0xsimao-ai) | `3f81e5803174182a7db07eca87849d2b3d571113` | none stated | Kiro Auto (model ID not exposed) | the skill's sequential fallback: 12 lenses in sequence, no subagents | 6.4 | 4.0 min |
| sc-auditor | [Archethect/sc-auditor](https://github.com/Archethect/sc-auditor) | `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8` | README: "All rights reserved" | Kiro Auto (model ID not exposed) | the skill's serial fallback; Foundry PoCs run | 12.5 | 7.8 min |
| cdsecurity | [CDSecurity/cdsecurity-skills](https://github.com/CDSecurity/cdsecurity-skills) | `930cc41bf0baa36d46e7d49f7e9db20226869ddf` | MIT | Kiro Auto (model ID not exposed) | `audit-prep` (an audit-readiness checklist, not a bug hunter), `--no-scan`; code-located failures exported | 3.2 | 5.4 min |
| auditmos | [auditmos/skills](https://github.com/auditmos/skills) | `c958b3abb0ce189d9f39a05caf94b5a5da655010` | MIT | Kiro Auto (model ID not exposed) | full security-audit path; no tests run | 4.9 | 3.0 min |
| gebug-audit | [TarasBrilian/gebug-audit](https://github.com/TarasBrilian/gebug-audit) | `4069946bfddb215db4a153f6c6dabf28e865c646` | MIT | Kiro Auto (model ID not exposed) | full; no fork RPC, so PoCs deploy from source | 14.2 | 7.0 min |
| zeroskills | [zerocoolailabs/ZeroSkills](https://github.com/zerocoolailabs/ZeroSkills) | `026efbe622930d86a3d2c2a520523e89bd02ebf7` | none stated | Kiro Auto (model ID not exposed) | each detector's gates and probes applied in turn; PoC tests written | 6.0 | 3.9 min |
| scv-scan | [kadenzipfel/scv-scan](https://github.com/kadenzipfel/scv-scan) | `114985581450cfed35c277831a065c6478e2c328` | none stated | Kiro Auto (model ID not exposed) | full | 3.6 | 2.1 min |
| Proof of Audits | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | own methods only | | ~50 min active (262 min wall clock) |
| Proof of Audits + all skills | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | Proof of Audits plus the findings of the 12 solo skills above | | ~64 min active (262 min wall clock) |
| GPTScan | [GPTScan/GPTScan](https://github.com/GPTScan/GPTScan) | `29a174773bd526c32ab7d6a8c78a63870330ccc7` | AGPL-3.0 | - | unavailable: needs an OpenAI API key | - | - |

Per case, each solo skill folder holds the skill's own `report.md` and `findings.json` from this run. No skill's own
files are copied into this repo. The two Proof of Audits entries publish `findings.json` only (title, severity, file,
lines, description). Proof of Audits credits are blank until usage records are added; its times are estimated from
file timestamps, and wall clock includes idle and waiting time. The combined entry's time does not include the 12 solo
runs it depends on (60.2 min and 91.7 credits per case together).
