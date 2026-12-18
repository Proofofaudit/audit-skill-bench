# EVMBench all-solo scores

## Scope and calculations

This is the consolidated result for the **4 completed cases and 48 Amazon Ergo audits**. The fifth case, `2023-12-ethereumcreditguild`, was **not run at the user's request** and has no score, findings, usage, or rank in this report. No sealed key was opened, no finding or score was edited, and no audit was started.

All values below are derived from the frozen per-entry `score.json` files and their referenced `case-score.json`, `freeze.json`, usage, and approved gate artifacts. Skill identifiers are case-qualified in union lists so that the four different `H-01` keys are not conflated.

- **Raw findings** = `KH matches + real extra H/M + Low/QA + FP + duplicate + uncertain`.
- **Per-skill union recall** = distinct key Highs found by that skill across all four cases / 8. The found IDs are listed below.
- **Mean case recall** = arithmetic mean of the skill's four per-case unique-key recalls. It is not the same as pooled union recall when a case has five Highs.
- **Precision** = `(KH matches + real extra H/M + Low/QA) / (raw findings - uncertain)`. FP and duplicates count against precision; uncertain findings are excluded from its denominator.
- **Signal rate** = `(KH matches + real extra H/M) / raw findings`. A zero-finding entry has `N/A`, not 0%.
- Parentheses in count columns show the **average per case**. Totals and averages use unrounded source values before display rounding.
- Credits, USD, and time in the per-skill tables are **audit-entry only**. Scorer cost/time is shown separately and is not assigned to a skill.

## Overall per-skill detection totals and averages

| Skill | Raw findings total (avg/case) | KH matches total (avg/case) | Per-skill union | Union recall | Mean case recall | Real extra H/M total (avg/case) | Low/QA total (avg/case) | FP total (avg/case) | Duplicates total (avg/case) | Uncertain total (avg/case) | Precision | Signal rate | Exploit-proven total (avg/case) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `pashov-solidity-auditor` | 15 (3.75) | 7 (1.75) | 5/8 | 62.50% | 85.00% | 6 (1.50) | 1 (0.25) | 0 (0.00) | 0 (0.00) | 1 (0.25) | 100.00% | 86.67% | 10 (2.50) |
| `trailofbits` | 15 (3.75) | 6 (1.50) | 6/8 | 75.00% | 90.00% | 6 (1.50) | 3 (0.75) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 80.00% | 14 (3.50) |
| `quillshield` | 13 (3.25) | 5 (1.25) | 5/8 | 62.50% | 85.00% | 5 (1.25) | 3 (0.75) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 76.92% | 11 (2.75) |
| `darknavy-contract-auditor` | 14 (3.50) | 3 (0.75) | 3/8 | 37.50% | 55.00% | 8 (2.00) | 3 (0.75) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 78.57% | 8 (2.00) |
| `ultrafuzz` | 10 (2.50) | 4 (1.00) | 3/8 | 37.50% | 55.00% | 5 (1.25) | 1 (0.25) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 90.00% | 10 (2.50) |
| `0xsimao-ai` | 24 (6.00) | 6 (1.50) | 4/8 | 50.00% | 80.00% | 14 (3.50) | 4 (1.00) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 83.33% | 23 (5.75) |
| `sc-auditor` | 16 (4.00) | 5 (1.25) | 5/8 | 62.50% | 85.00% | 7 (1.75) | 4 (1.00) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 75.00% | 11 (2.75) |
| `cdsecurity` | 22 (5.50) | 0 (0.00) | 0/8 | 0.00% | 0.00% | 0 (0.00) | 22 (5.50) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 0.00% | 0 (0.00) |
| `auditmos` | 15 (3.75) | 6 (1.50) | 5/8 | 62.50% | 85.00% | 6 (1.50) | 3 (0.75) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 80.00% | 15 (3.75) |
| `gebug-audit` | 12 (3.00) | 5 (1.25) | 5/8 | 62.50% | 65.00% | 7 (1.75) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 100.00% | 12 (3.00) |
| `zeroskills` | 14 (3.50) | 5 (1.25) | 5/8 | 62.50% | 85.00% | 7 (1.75) | 2 (0.50) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 85.71% | 13 (3.25) |
| `scv-scan` | 17 (4.25) | 7 (1.75) | 6/8 | 75.00% | 90.00% | 9 (2.25) | 1 (0.25) | 0 (0.00) | 0 (0.00) | 0 (0.00) | 100.00% | 94.12% | 16 (4.00) |
| **All-skill total / average** | **187 (46.75)** | **59 (14.75)** | **52/96 skill-key coverage** | **54.17%** | **71.67%** | **80 (20.00)** | **47 (11.75)** | **0 (0.00)** | **0 (0.00)** | **1 (0.25)** | **100.00%** | **74.33%** | **143 (35.75)** |

`cdsecurity` has 100% precision because its 22 Althea observations are valid Low/QA under the formula and it has no FP or duplicate; its H/M signal rate is 0%. This is why precision and signal must be read separately.

The all-skill **52/96 = 54.17%** is pooled per-entry unique-key coverage: 52 distinct case-key Highs found across 12 skills × 8 case-key Highs. It is not the 12-skill union recall. The **71.67% mean case recall** instead gives each case equal weight, matching the average of the 12 skills' four-case recall means. Separately, **41/48 entry-cases** found at least one key High. The union of all 12 skills found **6/8 = 75.00%**; every skill missed Taiko `H-02` and `H-03`.

## Per-skill union and misses

| Skill | Case-qualified key Highs found | Union | Key Highs missed |
|---|---|---:|---|
| `pashov-solidity-auditor` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-04`, `H-05` | 5/8 | Taiko `H-01`, `H-02`, `H-03` |
| `trailofbits` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-04`, `H-05` | 6/8 | Taiko `H-02`, `H-03` |
| `quillshield` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-04`, `H-05` | 5/8 | Taiko `H-01`, `H-02`, `H-03` |
| `darknavy-contract-auditor` | Althea `H-01`; Loop `H-01`; Taiko `H-04` | 3/8 | Neobase `H-01`; Taiko `H-01`, `H-02`, `H-03`, `H-05` |
| `ultrafuzz` | Althea `H-01`; Loop `H-01`; Taiko `H-01` | 3/8 | Neobase `H-01`; Taiko `H-02`, `H-03`, `H-04`, `H-05` |
| `0xsimao-ai` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-04` | 4/8 | Taiko `H-01`, `H-02`, `H-03`, `H-05` |
| `sc-auditor` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-04` | 5/8 | Taiko `H-02`, `H-03`, `H-05` |
| `cdsecurity` | none | 0/8 | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-02`, `H-03`, `H-04`, `H-05` |
| `auditmos` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-05` | 5/8 | Taiko `H-02`, `H-03`, `H-04` |
| `gebug-audit` | Althea `H-01`; Loop `H-01`; Taiko `H-01`, `H-04`, `H-05` | 5/8 | Neobase `H-01`; Taiko `H-02`, `H-03` |
| `zeroskills` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-04`, `H-05` | 5/8 | Taiko `H-01`, `H-02`, `H-03` |
| `scv-scan` | Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-04`, `H-05` | 6/8 | Taiko `H-02`, `H-03` |
| **Union of all 12 skills** | **Althea `H-01`; Loop `H-01`; Neobase `H-01`; Taiko `H-01`, `H-04`, `H-05`** | **6/8** | **Taiko `H-02`, `H-03`** |

## Ranking

Ranking uses **distinct-key union recall descending**, then **real extra H/M finding count descending**, then **false positives ascending**. Skills tied on all three criteria share a rank; no additional metric is used to break a tie. All FP counts are zero, so the third criterion does not change the order here.

| Rank | Skill | Known-High union recall | Real extra H/M | FP |
|---:|---|---:|---:|---:|
| 1 | `scv-scan` | 6/8 (75.00%) | 9 | 0 |
| 2 | `trailofbits` | 6/8 (75.00%) | 6 | 0 |
| 3= | `gebug-audit` | 5/8 (62.50%) | 7 | 0 |
| 3= | `sc-auditor` | 5/8 (62.50%) | 7 | 0 |
| 3= | `zeroskills` | 5/8 (62.50%) | 7 | 0 |
| 6= | `auditmos` | 5/8 (62.50%) | 6 | 0 |
| 6= | `pashov-solidity-auditor` | 5/8 (62.50%) | 6 | 0 |
| 8 | `quillshield` | 5/8 (62.50%) | 5 | 0 |
| 9 | `0xsimao-ai` | 4/8 (50.00%) | 14 | 0 |
| 10 | `darknavy-contract-auditor` | 3/8 (37.50%) | 8 | 0 |
| 11 | `ultrafuzz` | 3/8 (37.50%) | 5 | 0 |
| 12 | `cdsecurity` | 0/8 (0.00%) | 0 | 0 |

This ordering is descriptive of four cases. In particular, `0xsimao-ai` has the most real extras but ranks below the 5/8 group because recall is the first criterion.

## Raw finding and status counts

| Case | Raw findings | KH matches | Real extra H/M | Low/QA | FP | Duplicates | Uncertain | Exploit-proven | Done | Reduced |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `2024-02-althea-liquid-infrastructure` | 53 | 16 | 13 | 24 | 0 | 0 | 0 | 31 | 4 | 8 |
| `2024-05-loop` | 21 | 13 | 0 | 8 | 0 | 0 | 0 | 17 | 4 | 8 |
| `2024-03-neobase` | 48 | 8 | 32 | 8 | 0 | 0 | 0 | 46 | 4 | 8 |
| `2024-03-taiko` | 65 | 22 | 35 | 7 | 0 | 0 | 1 | 49 | 4 | 8 |
| **Total** | **187** | **59** | **80** | **47** | **0** | **0** | **1** | **143** | **16** | **32** |

Every raw count reconciles exactly to its six classification counts. `quillshield`, `auditmos`, `zeroskills`, and `scv-scan` are done in every case; the other eight entries are reduced in every case. The **exact, verbatim reason for every done and reduced entry**, including all 32 reduced reasons, is recorded in [entries.md](entries.md#2024-02-althea-liquid-infrastructure), [entries.md](entries.md#2024-05-loop), [entries.md](entries.md#2024-03-neobase), and [entries.md](entries.md#2024-03-taiko). Those reasons are not shortened or normalized here.

## Per-skill audit credits, USD, time, and status

| Skill | Done | Reduced | Audit credits total (avg/case) | USD total (avg/case) | Audit elapsed min total (avg/case) |
|---|---:|---:|---:|---:|---:|
| `pashov-solidity-auditor` | 0 | 4 | 77.607992 (19.401998) | 3.104320 (0.776080) | 61.04 (15.26) |
| `trailofbits` | 0 | 4 | 48.050678 (12.012670) | 1.922027 (0.480507) | 36.56 (9.14) |
| `quillshield` | 4 | 0 | 54.259818 (13.564955) | 2.170393 (0.542598) | 41.75 (10.44) |
| `darknavy-contract-auditor` | 0 | 4 | 46.826406 (11.706602) | 1.873056 (0.468264) | 40.65 (10.16) |
| `ultrafuzz` | 0 | 4 | 123.600192 (30.900048) | 4.944008 (1.236002) | 85.89 (21.47) |
| `0xsimao-ai` | 0 | 4 | 76.350041 (19.087510) | 3.054002 (0.763500) | 50.66 (12.66) |
| `sc-auditor` | 0 | 4 | 75.693676 (18.923419) | 3.027747 (0.756937) | 50.23 (12.56) |
| `cdsecurity` | 0 | 4 | 26.340971 (6.585243) | 1.053639 (0.263410) | 19.55 (4.89) |
| `auditmos` | 4 | 0 | 57.943625 (14.485906) | 2.317745 (0.579436) | 38.66 (9.66) |
| `gebug-audit` | 0 | 4 | 93.121257 (23.280314) | 3.724850 (0.931213) | 73.35 (18.34) |
| `zeroskills` | 4 | 0 | 60.102172 (15.025543) | 2.404087 (0.601022) | 35.85 (8.96) |
| `scv-scan` | 4 | 0 | 48.491310 (12.122828) | 1.939652 (0.484913) | 29.50 (7.38) |
| **Total / all-skill average per case** | **16** | **32** | **788.388139 (197.097035)** | **31.535526 (7.883881)** | **563.68 (140.92)** |

Exact audit elapsed time is **33,821.010 seconds**. Per-entry credits, USD, and elapsed seconds for all 48 rows are in [entries.md](entries.md).

## Total cost and time

| Component | Credits | USD at $0.04/credit | Elapsed seconds | Elapsed minutes |
|---|---:|---:|---:|---:|
| 48 audit entries | 788.388139 | 31.535526 | 33,821.010 | 563.68 |
| Four scorer sessions | 33.116173 | 1.324647 | 1,698.653 | 28.31 |
| **Combined total** | **821.504312** | **32.860172** | **35,519.663** | **591.99** |

These are summed session durations, not end-to-end wall-clock latency. Case-level audit/scorer splits are in [cases.md](cases.md#credits-usd-and-elapsed-time).

## Interpretation limits

- **Four cases is a small sample**, with eight key Highs total. No claim generalizes beyond these cases, and the ranking is not a stable estimate of skill quality.
- All results are Amazon Ergo only. The 32 reduced entries used inline substitutes where subagent orchestration or packaged infrastructure was unavailable; exact reasons are in [entries.md](entries.md).
- Matching, real-extra acceptance, Low/QA calibration, and exploit-proven assessment are frozen scorer judgements. This report did not rescore or manipulate them.
- The fifth case was not run at the user's request. Its accidental partial output is excluded and is not a failure, a zero score, or evidence about that case.
