# CTFBench entries

Each solo skill ran alone, following its own README or SKILL.md, one session per skill over all 11 cases. Credits are filled in from usage records.

| Entry | Repository | Commit | Licence | Model | Run mode | Credits |
|---|---|---|---|---|---|---|
| pashov-solidity-auditor | [pashov/skills (solidity-auditor)](https://github.com/pashov/skills) | `eacfc09b365d2697b83355909d0300607e596ffc` | MIT | workflow default (Claude; exact model ID not exposed) | reduced: one pass; the 12 agents were emulated by one session | |
| trailofbits | [trailofbits/skills](https://github.com/trailofbits/skills) | `149d7b21f4067765b82e67029730b42d228ef4b4` | CC BY-SA 4.0 | workflow default (Claude; exact model ID not exposed) | subagent steps run inline; no Echidna/Medusa | |
| quillshield | [quillai-network/quillshield_skills](https://github.com/quillai-network/quillshield_skills) | `0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf` | MIT | workflow default (Claude; exact model ID not exposed) | full | |
| darknavy-contract-auditor | [DarkNavySecurity/web3-skills (contract-auditor)](https://github.com/DarkNavySecurity/web3-skills) | `2d00159558dd921d67fc90106a83557e963adf33` | MIT | workflow default (Claude; exact model ID not exposed) | DEEP mode with agents run inline (reduced) | |
| ultrafuzz | [monad-developers/ultrafuzz](https://github.com/monad-developers/ultrafuzz) | `093e3b19196ff9c75c9f3ca5641f0db7160c6360` | MIT | workflow default (Claude; exact model ID not exposed) | reduced: orchestrator followed by hand, no stateful fuzz campaign | |
| 0xsimao-ai | [0xsimao/0xsimao-ai](https://github.com/0xsimao/0xsimao-ai) | `3f81e5803174182a7db07eca87849d2b3d571113` | none stated | workflow default (Claude; exact model ID not exposed) | reduced: 12 lenses run in sequence, no subagents | |
| sc-auditor | [Archethect/sc-auditor](https://github.com/Archethect/sc-auditor) | `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8` | README: "All rights reserved" | workflow default (Claude; exact model ID not exposed) | serial fallback; no Aderyn/Echidna/Solodit | |
| cdsecurity | [CDSecurity/cdsecurity-skills](https://github.com/CDSecurity/cdsecurity-skills) | `930cc41bf0baa36d46e7d49f7e9db20226869ddf` | MIT | workflow default (Claude; exact model ID not exposed) | full `audit-prep` (an audit-readiness checklist); agents inline | |
| auditmos | [auditmos/skills](https://github.com/auditmos/skills) | `c958b3abb0ce189d9f39a05caf94b5a5da655010` | MIT | workflow default (Claude; exact model ID not exposed) | full; PoCs written, not run | |
| gebug-audit | [TarasBrilian/gebug-audit](https://github.com/TarasBrilian/gebug-audit) | `4069946bfddb215db4a153f6c6dabf28e865c646` | MIT | workflow default (Claude; exact model ID not exposed) | reduced: no Slither/Echidna/Halmos; agents inline | |
| zeroskills | [zerocoolailabs/ZeroSkills](https://github.com/zerocoolailabs/ZeroSkills) | `026efbe622930d86a3d2c2a520523e89bd02ebf7` | none stated | workflow default (Claude; exact model ID not exposed) | full | |
| scv-scan | [kadenzipfel/scv-scan](https://github.com/kadenzipfel/scv-scan) | `114985581450cfed35c277831a065c6478e2c328` | none stated | workflow default (Claude; exact model ID not exposed) | full | |
| Proof of Audits | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | own methods only | |
| Proof of Audits + all skills | private | private | private | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | Proof of Audits plus the findings of the 12 solo skills above | |
| GPTScan | [GPTScan/GPTScan](https://github.com/GPTScan/GPTScan) | - | - | - | not run: needs an OpenAI API key | |

Per case, each solo skill folder holds the skill's own `report.md` and `findings.json`. The two Proof of Audits entries publish `findings.json` only (title, severity, file, lines, description).
