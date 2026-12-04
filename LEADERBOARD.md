# Leaderboard

Results pending. The first runs are in progress.

## Overview

Each cell: **recall** (known bugs found / known bugs) · **false positives**. Full numbers are in the benchmark tables below.

| Rank | Skill | EVMBench | ScaBench | CTFBench (preliminary) | forefy |
|---|---|---|---|---|---|
| | Proof of Audits + all skills below | | | 100% · 0 (3 on clean) | |
| | Proof of Audits | | | 100% · 0 (6 on clean) | |
| | pashov/skills | | | 43% · 0 (6 on clean) | |
| | trailofbits/skills | | | 100% · 0 (8 on clean) | |
| | quillai-network/quillshield_skills | | | 100% · 0 (13 on clean) | |
| | DarkNavySecurity/web3-skills | | | 100% · 0 (7 on clean) | |
| | monad-developers/ultrafuzz | | | 100% · 0 (2 on clean) | |
| | 0xsimao/0xsimao-ai | | | 71% · 0 (10 on clean) | |
| | Archethect/sc-auditor | | | 100% · 0 (7 on clean) | |
| | CDSecurity/cdsecurity-skills | | | 14% · 0 (112 on clean) | |
| | auditmos/skills | | | 100% · 0 (10 on clean) | |
| | TarasBrilian/gebug-audit | | | 57% · 0 (8 on clean) | |
| | zerocoolailabs/ZeroSkills | | | 71% · 0 (0 on clean) | |
| | kadenzipfel/scv-scan | | | 100% · 0 (3 on clean) | |
| | GPTScan/GPTScan | | | unavailable | |

Rank: most known bugs found across the benchmarks, then most real extra bugs, then fewest false positives.

Not run here: SCONE-bench (needs Docker, an archive RPC and an Etherscan key), W3SA (gated dataset), CyberChainBench
(only its detection task runs offline). GPTScan needs an OpenAI API key, so it is shown as unavailable.

## EVMBench

Cases: _pending_ · Known bugs: _pending_ · Run: _pending_

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | Proof of Audits + all skills below | | | | | | | | | | | | |
| | Proof of Audits | | | | | | | | | | | | |
| | pashov/skills | | | | | | | | | | | | |
| | trailofbits/skills | | | | | | | | | | | | |
| | quillai-network/quillshield_skills | | | | | | | | | | | | |
| | DarkNavySecurity/web3-skills | | | | | | | | | | | | |
| | monad-developers/ultrafuzz | | | | | | | | | | | | |
| | 0xsimao/0xsimao-ai | | | | | | | | | | | | |
| | Archethect/sc-auditor | | | | | | | | | | | | |
| | CDSecurity/cdsecurity-skills | | | | | | | | | | | | |
| | auditmos/skills | | | | | | | | | | | | |
| | TarasBrilian/gebug-audit | | | | | | | | | | | | |
| | zerocoolailabs/ZeroSkills | | | | | | | | | | | | |
| | kadenzipfel/scv-scan | | | | | | | | | | | | |
| | GPTScan/GPTScan | | | | | | | | | | | | |

## ScaBench

Cases: _pending_ · Known bugs: _pending_ · Run: _pending_

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | Proof of Audits + all skills below | | | | | | | | | | | | |
| | Proof of Audits | | | | | | | | | | | | |
| | pashov/skills | | | | | | | | | | | | |
| | trailofbits/skills | | | | | | | | | | | | |
| | quillai-network/quillshield_skills | | | | | | | | | | | | |
| | DarkNavySecurity/web3-skills | | | | | | | | | | | | |
| | monad-developers/ultrafuzz | | | | | | | | | | | | |
| | 0xsimao/0xsimao-ai | | | | | | | | | | | | |
| | Archethect/sc-auditor | | | | | | | | | | | | |
| | CDSecurity/cdsecurity-skills | | | | | | | | | | | | |
| | auditmos/skills | | | | | | | | | | | | |
| | TarasBrilian/gebug-audit | | | | | | | | | | | | |
| | zerocoolailabs/ZeroSkills | | | | | | | | | | | | |
| | kadenzipfel/scv-scan | | | | | | | | | | | | |
| | GPTScan/GPTScan | | | | | | | | | | | | |

## CTFBench

Cases: 11 (7 with one injected bug, 4 error-free) · Known bugs: 7 · Run: [2026-12-ctfbench](runs/2026-12-ctfbench/) · **preliminary**

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| – | Proof of Audits + all skills below | – / – / 7 | 100% | 7 | 8 | 0 (3 on clean cases) | 100% | 13 | | | ~15 min | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| – | Proof of Audits | – / – / 7 | 100% | 7 | 16 | 0 (6 on clean cases) | 100% | 13 | | | ~13 min | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| 1 | monad-developers/ultrafuzz (reduced) | – / – / 7 | 100% | 9 | 6 | 0 (2 on clean cases) | 100% | 11 | | | ~0.7 min | workflow default (Claude; exact ID not exposed) | `093e3b19` |
| 2 | quillai-network/quillshield_skills | – / – / 7 | 100% | 9 | 31 | 0 (13 on clean cases) | 100% | 10 | | | ~0.9 min | workflow default (Claude; exact ID not exposed) | `0cd0057d` |
| 3 | DarkNavySecurity/web3-skills (reduced) | – / – / 7 | 100% | 8 | 16 | 0 (7 on clean cases) | 100% | 0 | | | ~0.8 min | workflow default (Claude; exact ID not exposed) | `2d001595` |
| 4 | trailofbits/skills | – / – / 7 | 100% | 8 | 21 | 0 (8 on clean cases) | 100% | 9 | | | ~0.9 min | workflow default (Claude; exact ID not exposed) | `149d7b21` |
| 5 | auditmos/skills | – / – / 7 | 100% | 8 | 22 | 0 (10 on clean cases) | 100% | 0 | | | ~0.7 min | workflow default (Claude; exact ID not exposed) | `c958b3ab` |
| 6 | kadenzipfel/scv-scan | – / – / 7 | 100% | 6 | 10 | 0 (3 on clean cases) | 100% | 0 | | | ~0.3 min | workflow default (Claude; exact ID not exposed) | `11498558` |
| 7 | Archethect/sc-auditor | – / – / 7 | 100% | 6 | 18 | 0 (7 on clean cases) | 100% | 7 | | | ~2.5 min | workflow default (Claude; exact ID not exposed) | `942cc131` |
| 8 | zerocoolailabs/ZeroSkills | – / – / 5 | 71% | 4 | 1 | 0 (0 on clean cases) | 100% | 0 | | | ~0.4 min | workflow default (Claude; exact ID not exposed) | `026efbe6` |
| 9 | 0xsimao/0xsimao-ai (reduced) | – / – / 5 | 71% | 3 | 21 | 0 (10 on clean cases) | 100% | 0 | | | ~0.6 min | workflow default (Claude; exact ID not exposed) | `3f81e580` |
| 10 | TarasBrilian/gebug-audit (reduced) | – / – / 4 | 57% | 2 | 15 | 0 (8 on clean cases) | 100% | 4 | | | ~3.6 min | workflow default (Claude; exact ID not exposed) | `4069946b` |
| 11 | pashov/skills (reduced) | – / – / 3 | 43% | 0 | 14 | 0 (6 on clean cases) | 100% | 0 | | | ~1.0 min | workflow default (Claude; exact ID not exposed) | `eacfc09b` |
| 12 | CDSecurity/cdsecurity-skills | – / – / 1 | 14% | 2 | 311 | 0 (112 on clean cases) | 100% | 0 | | | ~0.5 min | workflow default (Claude; exact ID not exposed) | `930cc41b` |
| – | GPTScan/GPTScan | unavailable: needs an OpenAI API key | | | | | | | | | | | |

Preliminary. The CTFBench key has no severities, so known bugs are shown as a total only. No finding made a wrong claim,
so every entry has 0 false positives and 100% precision under this leaderboard's definitions. CTFBench itself counts
every alert on an error-free contract as a false positive; that count is shown in brackets and is the third ranking key
here. Real extra bugs are counted once per case. Solo skills ran on the same model and are ranked against each other;
the two Proof of Audits entries ran on other models, so they are listed but not ranked. "(reduced)" marks skills that
could not run every step of their own process; see [entries.md](runs/2026-12-ctfbench/entries.md). Full scores,
CTFBench's VDR and OI metrics, and who found each bug: [scores.md](runs/2026-12-ctfbench/scores.md). Credits are
added from usage records.

## forefy

Cases: _pending_ · Known bugs: _pending_ · Run: _pending_

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| | Proof of Audits + all skills below | | | | | | | | | | | | |
| | Proof of Audits | | | | | | | | | | | | |
| | pashov/skills | | | | | | | | | | | | |
| | trailofbits/skills | | | | | | | | | | | | |
| | quillai-network/quillshield_skills | | | | | | | | | | | | |
| | DarkNavySecurity/web3-skills | | | | | | | | | | | | |
| | monad-developers/ultrafuzz | | | | | | | | | | | | |
| | 0xsimao/0xsimao-ai | | | | | | | | | | | | |
| | Archethect/sc-auditor | | | | | | | | | | | | |
| | CDSecurity/cdsecurity-skills | | | | | | | | | | | | |
| | auditmos/skills | | | | | | | | | | | | |
| | TarasBrilian/gebug-audit | | | | | | | | | | | | |
| | zerocoolailabs/ZeroSkills | | | | | | | | | | | | |
| | kadenzipfel/scv-scan | | | | | | | | | | | | |
| | GPTScan/GPTScan | | | | | | | | | | | | |

## Columns

- **Known bugs found:** answer-key bugs the skill reported, by severity (High / Medium).
- **Recall:** known bugs found ÷ known bugs in the answer key.
- **Real extra bugs:** high or medium bugs outside the answer key, checked against the code.
- **Low / QA:** real low-impact issues.
- **False positives:** reported issues that are not real.
- **Precision:** (known bugs found + real extra bugs + low/QA) ÷ everything reported.
- **Exploit-proven findings:** findings that came with a passing exploit or test.
- **Credits / USD / time per case:** averages over the run's cases. USD = Kiro credits × $0.04.
- **Model:** the model the skill ran on. Entries are only ranked against entries on the same model.
- **Skill commit:** the exact version that was run.
- **Proof of Audits + all skills below:** our results combined with the findings of every skill in this table, scored
  the same way.
