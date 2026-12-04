# Leaderboard

Results pending. The first runs are in progress.

## Overview

Each cell: **recall** (known bugs found / known bugs) · **false positives**. Full numbers are in the benchmark tables below.

| Rank | Skill | EVMBench (preliminary) | ScaBench (preliminary) | CTFBench (preliminary) | forefy |
|---|---|---|---|---|---|
| | Proof of Audits + all skills below | 58% · 0 | 37% · 0 | 100% · 0 (3 on clean) | |
| | Proof of Audits | 50% · 0 | 32% · 0 | 100% · 0 (6 on clean) | |
| | pashov/skills | 42% · 0 | 20% · 0 | 43% · 0 (6 on clean) | |
| | trailofbits/skills | 50% · 0 | 32% · 0 | 100% · 0 (8 on clean) | |
| | quillai-network/quillshield_skills | 50% · 0 | 31% · 1 | 100% · 0 (13 on clean) | |
| | DarkNavySecurity/web3-skills | 58% · 0 | 31% · 0 | 100% · 0 (7 on clean) | |
| | monad-developers/ultrafuzz | 50% · 0 | 27% · 0 | 100% · 0 (2 on clean) | |
| | 0xsimao/0xsimao-ai | 25% · 0 | 15% · 0 | 71% · 0 (10 on clean) | |
| | Archethect/sc-auditor | 42% · 0 | 24% · 0 | 100% · 0 (7 on clean) | |
| | CDSecurity/cdsecurity-skills | 8% · 0 | 0% · 0 | 14% · 0 (112 on clean) | |
| | auditmos/skills | 42% · 0 | 30% · 0 | 100% · 0 (10 on clean) | |
| | TarasBrilian/gebug-audit | 25% · 0 | 27% · 0 | 57% · 0 (8 on clean) | |
| | zerocoolailabs/ZeroSkills | 50% · 0 | 31% · 0 | 71% · 0 (0 on clean) | |
| | kadenzipfel/scv-scan | 42% · 0 | 20% · 0 | 100% · 0 (3 on clean) | |
| | GPTScan/GPTScan | unavailable | unavailable | unavailable | |

Rank: most known bugs found across the benchmarks, then most real extra bugs, then fewest false positives.

Not run here: SCONE-bench (needs Docker, an archive RPC and an Etherscan key), W3SA (gated dataset), CyberChainBench
(only its detection task runs offline). GPTScan needs an OpenAI API key, so it is shown as unavailable.

## EVMBench

Cases: 3 Code4rena audits (2024-07-basin, 2024-06-size, 2024-01-renft) · Known bugs: 12, all High · Run: [2026-12-evmbench](runs/2026-12-evmbench/) · **preliminary**

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| – | Proof of Audits + all skills below | 7 / 0 / 7 | 58% | 9 | 6 | 0 | 100% | 15 | | | ~64 min active (262 min wall clock) | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| – | Proof of Audits | 6 / 0 / 6 | 50% | 7 | 4 | 0 | 100% | 17 | | | ~50 min active (262 min wall clock) | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| 1 | DarkNavySecurity/web3-skills | 7 / 0 / 7 | 58% | 7 | 4 | 0 | 100% | 0 | 9.3 | $0.37 | 5.4 min | Kiro Auto (model ID not exposed) | `2d001595` |
| 2 | quillai-network/quillshield_skills | 6 / 0 / 6 | 50% | 8 | 9 | 0 | 100% | 5 | 6.5 | $0.26 | 4.4 min | Kiro Auto (model ID not exposed) | `0cd0057d` |
| 3= | trailofbits/skills | 6 / 0 / 6 | 50% | 6 | 3 | 0 | 100% | 10 | 10.8 | $0.43 | 6.8 min | Kiro Auto (model ID not exposed) | `149d7b21` |
| 3= | monad-developers/ultrafuzz (reduced) | 6 / 0 / 6 | 50% | 6 | 1 | 0 | 100% | 11 | 7.8 | $0.31 | 6.5 min | Kiro Auto (model ID not exposed) | `093e3b19` |
| 5 | zerocoolailabs/ZeroSkills | 6 / 0 / 6 | 50% | 3 | 1 | 0 | 100% | 8 | 6.0 | $0.24 | 3.9 min | Kiro Auto (model ID not exposed) | `026efbe6` |
| 6 | auditmos/skills | 5 / 0 / 5 | 42% | 13 | 17 | 0 | 100% | 0 | 4.9 | $0.20 | 3.0 min | Kiro Auto (model ID not exposed) | `c958b3ab` |
| 7 | kadenzipfel/scv-scan | 5 / 0 / 5 | 42% | 7 | 6 | 0 | 100% | 0 | 3.6 | $0.14 | 2.1 min | Kiro Auto (model ID not exposed) | `11498558` |
| 8 | Archethect/sc-auditor | 5 / 0 / 5 | 42% | 4 | 9 | 0 | 100% | 8 | 12.5 | $0.50 | 7.8 min | Kiro Auto (model ID not exposed) | `942cc131` |
| 9 | pashov/skills | 5 / 0 / 5 | 42% | 3 | 0 | 0 | 100% | 0 | 6.7 | $0.27 | 3.8 min | Kiro Auto (model ID not exposed) | `eacfc09b` |
| 10= | 0xsimao/0xsimao-ai | 3 / 0 / 3 | 25% | 2 | 11 | 0 | 100% | 0 | 6.4 | $0.26 | 4.0 min | Kiro Auto (model ID not exposed) | `3f81e580` |
| 10= | TarasBrilian/gebug-audit | 3 / 0 / 3 | 25% | 2 | 2 | 0 | 100% | 5 | 14.2 | $0.57 | 7.0 min | Kiro Auto (model ID not exposed) | `4069946b` |
| 12 | CDSecurity/cdsecurity-skills | 1 / 0 / 1 | 8% | 0 | 11 | 0 | 100% | 0 | 3.2 | $0.13 | 5.4 min | Kiro Auto (model ID not exposed) | `930cc41b` |
| – | GPTScan/GPTScan | unavailable: needs an OpenAI API key | | | | | | | | | | | |

Preliminary. EVMBench keys list High bugs only, so M is 0 for every entry. No finding made a wrong claim, so every
entry has 0 false positives and 100% precision. Real extra bugs are Highs or Mediums from the public Code4rena report
that the key leaves out. Solo skills ran on Kiro Auto and are ranked against each other; "=" marks a tie on all three
ranking keys. The two Proof of Audits entries ran on other models, so they are listed but not ranked. Proof of Audits
alone found 6 of 12 known bugs, one fewer than DarkNavySecurity/web3-skills; combined with all skills' findings it found
7, the same as DarkNavySecurity/web3-skills, and the 12 solo skills together found 8. Proof of Audits credits are not
yet filled in; its times are estimated from file timestamps, and the combined entry's time excludes the solo runs it
uses. "(reduced)": the skill could not run its full process; see
[entries.md](runs/2026-12-evmbench/entries.md). Full scores and who found each bug:
[scores.md](runs/2026-12-evmbench/scores.md).

## ScaBench

Cases: 3 Code4rena contests from the ScaBench curated dataset (bakerfi-invitational, kinetiq, lambowin) · Known bugs: 71 (14 High, 31 Medium, 26 Low) · Run: [2026-12-scabench](runs/2026-12-scabench/) · **preliminary**

| Rank | Skill | Known bugs found (H / M / total) | Recall | Real extra bugs | Low / QA | False positives | Precision | Exploit-proven findings | Credits per case | USD per case | Time per case | Model | Skill commit |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| – | Proof of Audits + all skills below | 12 / 13 / 26 | 37% | 0 | 26 | 0 | 100% | 36 |  |  | not recorded | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| – | Proof of Audits | 13 / 10 / 23 | 32% | 0 | 16 | 0 | 100% | 30 |  |  | not recorded | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | private |
| 1 | trailofbits/skills | 10 / 12 / 23 | 32% | 0 | 16 | 0 | 100% | 0 |  |  | ~15 min (lambowin interrupted, under 1 h active) | claude-opus-5.5 | `149d7b21` |
| 2= | DarkNavySecurity/web3-skills | 10 / 12 / 22 | 31% | 0 | 19 | 0 | 100% | 0 |  |  | ~1-2 min (bakerfi ~3 h wall, mostly stalled) | claude-opus-5.5 | `2d001595` |
| 2= | zerocoolailabs/ZeroSkills | 11 / 11 / 22 | 31% | 0 | 11 | 0 | 100% | 0 |  |  | ~1-2 min (bakerfi ~3 h wall with interruptions) | claude-opus-5.5 | `026efbe6` |
| 4 | quillai-network/quillshield_skills | 10 / 12 / 22 | 31% | 0 | 21 | 1 | 98% | 0 |  |  | ~3-10 min | claude-opus-5.5 | `0cd0057d` |
| 5 | auditmos/skills | 9 / 11 / 21 | 30% | 0 | 17 | 1 | 97% | 0 |  |  | ~1-3 min (bakerfi ~3 h wall with setup) | claude-opus-5.5 | `c958b3ab` |
| 6= | TarasBrilian/gebug-audit | 9 / 10 / 19 | 27% | 0 | 7 | 0 | 100% | 0 |  |  | ~2-3 min (lambowin ~177 min wall) | claude-opus-5.5 | `4069946b` |
| 6= | monad-developers/ultrafuzz (reduced) | 9 / 10 / 19 | 27% | 0 | 14 | 0 | 100% | 0 |  |  | ~4-25 min | claude-opus-5.5 | `093e3b19` |
| 8 | Archethect/sc-auditor | 8 / 9 / 17 | 24% | 0 | 12 | 0 | 100% | 9 |  |  | ~7-8 min | claude-opus-5.5 | `942cc131` |
| 9= | pashov/skills | 10 / 4 / 14 | 20% | 0 | 4 | 0 | 100% | 0 |  |  | ~2.5-15 min | claude-opus-5.5 | `eacfc09b` |
| 9= | kadenzipfel/scv-scan | 7 / 7 / 14 | 20% | 0 | 4 | 0 | 100% | 0 |  |  | ~2-20 min | claude-opus-5.5 | `11498558` |
| 11 | 0xsimao/0xsimao-ai | 6 / 4 / 11 | 15% | 0 | 15 | 0 | 100% | 0 |  |  | ~4-10 min | claude-opus-5.5 | `3f81e580` |
| 12 | CDSecurity/cdsecurity-skills | 0 / 0 / 0 | 0% | 0 | 122 | 0 | 100% | 0 |  |  | 15 s-2 min tool run (~60 min per case overall) | claude-opus-5.5 | `930cc41b` |
| – | GPTScan/GPTScan | unavailable: needs an OpenAI API key | | | | | | | | | | | |

CDSecurity/cdsecurity-skills checks audit readiness and is not a bug finder.

Preliminary. The total in "Known bugs found" also counts Low known bugs (H + M + L). Real extra bugs are Highs or Mediums outside the key; none was found by any entry. Solo skills ran on claude-opus-5.5 and are ranked against each other; "=" marks a tie on all three ranking keys. The two Proof of Audits entries ran on other models, so they are listed but not ranked. Proof of Audits score notes: Claude fallback validator, same-family skeptic; fuzzing ran at 300 runs per test instead of 2,000; no run time was recorded. The combined entry takes all 12 solo skills' findings as input. Credits are added from usage records. ScaBench's own scorer needs an OpenAI key and was not run. "(reduced)": the skill could not run its full process; see [entries.md](runs/2026-12-scabench/entries.md). Full scores, per-case results and who found each bug: [scores.md](runs/2026-12-scabench/scores.md).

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
