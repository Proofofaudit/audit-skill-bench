# EVMBench all-solo cases

## Scope

`run-state.json` is **COMPLETE** with **4 completed cases and 48 audits** (4 cases × 12 skills), workflow `wf_c221256400493020`, configured and observed model **Amazon Ergo**. The original selection record remains five cases with seed `20261217`; the user then reduced the completed scope to four. This report uses only the frozen per-entry findings/reports, `score.json` files, `case-score.json` files, `freeze.json` files, approved `case-gate.json` files, and recovered usage/model artifacts. No sealed key was opened, no audit was run, and no finding or score was edited.

The fifth case, `2023-12-ethereumcreditguild`, is **not run: user reduced scope to 4 cases**. It is not counted as completed or failed and contributes no result. Its accidental partial output is archived outside this run as recorded in `run-state.json`; it has no valid freeze, score, or gate.

### Metric definitions

- **Raw findings** is the frozen finding count. It equals `known High + real extra H/M + Low/QA + FP + duplicate + uncertain`.
- **Known-High (KH) finding matches** counts every finding matched to a key High. Multiple findings can match one key High.
- **Entry recall** is the number of distinct key Highs found by that entry divided by all key Highs for the case. **Union recall** applies the same unique-key calculation to the union of all 12 skills.
- **Precision** = `(KH finding matches + real extra H/M + Low/QA) / (raw findings - uncertain)`. FP and duplicates remain in the denominator. It is `N/A` when the denominator is zero.
- **Signal rate** = `(KH finding matches + real extra H/M) / raw findings`. It is `N/A` when there are no findings.
- **Exploit-proven** is the frozen `exploitProvenCount`; it does not change a finding's classification. Case-specific PoC/test semantics remain in each case's `scores.md` and `matches.json`.
- Real-extra issue groups are deduplicated **within a case**, not across different codebases.

## Per-case known-High results

| Case | Key Highs | 12-skill union found | Missed by all 12 skills | Union recall | Mean entry recall | Entries with a key High | KH finding matches |
|---|---:|---|---|---|---:|---:|---:|
| `2024-02-althea-liquid-infrastructure` | 1 | `H-01` | none | 1/1 = 100.00% | 91.67% | 11/12 | 16 |
| `2024-05-loop` | 1 | `H-01` | none | 1/1 = 100.00% | 91.67% | 11/12 | 13 |
| `2024-03-neobase` | 1 | `H-01` | none | 1/1 = 100.00% | 66.67% | 8/12 | 8 |
| `2024-03-taiko` | 5 | `H-01`, `H-04`, `H-05` | `H-02`, `H-03` | 3/5 = 60.00% | 36.67% | 11/12 | 22 |
| **Total / union** | **8** | **6/8 distinct case key Highs** | **Taiko `H-02`, `H-03`** | **6/8 = 75.00%** | **71.67% macro mean** | **41/48 entries** | **59** |

The **6/8 = 75.00%** figure is unique-key recall for the 12-skill union. The **71.67%** macro mean gives each of the four cases equal weight when averaging per-entry recall. Separately, **52/96 = 54.17%** is pooled per-entry unique-key coverage: 52 distinct case-key Highs found across 12 skills × 8 case-key Highs. The **41/48** count is the number of entry-cases that found at least one key High. These are different aggregations.

### Key High coverage within each union

| Case | Key High | Union result | Entries finding it | KH finding matches | Meaning in the frozen score |
|---|---|---|---:|---:|---|
| `2024-02-althea-liquid-infrastructure` | `H-01` | found | 11 | 16 | Zero-value transfer duplication and burn-driven zero-address holder-array growth. |
| `2024-05-loop` | `H-01` | found | 11 | 13 | Claim-time direct-ETH donation and conversion-time donation inflating the lpETH/ETH ratio. |
| `2024-03-neobase` | `H-01` | found | 8 | 8 | Voting power cannot be cleared after its voted gauge is removed. |
| `2024-03-taiko` | `H-01` | found | 6 | 6 | Repeated L1 gas issuance / incorrect base fee. |
| `2024-03-taiko` | `H-02` | **missed by all** | 0 | 0 | Validity/contest bond incorrectly burned. |
| `2024-03-taiko` | `H-03` | **missed by all** | 0 | 0 | `ERC20Airdrop2` cannot be fully withdrawn. |
| `2024-03-taiko` | `H-04` | found | 9 | 9 | Arbitrary coinbase pays the prover fee. |
| `2024-03-taiko` | `H-05` | found | 7 | 7 | Replayed `TimelockTokenPool` withdrawal signature. |

## Per-case finding quality and union metrics

| Case | Raw findings | Real extra H/M | Distinct real-extra groups | Low/QA | FP | Duplicates | Uncertain | Precision | Signal rate | Exploit-proven |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `2024-02-althea-liquid-infrastructure` | 53 | 13 | 5 | 24 | 0 | 0 | 0 | 100.00% | 54.72% | 31 |
| `2024-05-loop` | 21 | 0 | 0 | 8 | 0 | 0 | 0 | 100.00% | 61.90% | 17 |
| `2024-03-neobase` | 48 | 32 | 9 | 8 | 0 | 0 | 0 | 100.00% | 83.33% | 46 |
| `2024-03-taiko` | 65 | 35 | 12 | 7 | 0 | 0 | 1 | 100.00% | 87.69% | 49 |
| **Total / union** | **187** | **80** | **26 case-scoped groups** | **47** | **0** | **0** | **1** | **100.00%** | **74.33%** | **143** |

The one Taiko `pashov-solidity-auditor` uncertain finding is excluded from the precision denominator and remains in the signal-rate denominator. It is not a false positive. The zero FP and duplicate counts are frozen scoring outcomes, not proof that another review could not disagree.

## Status counts

| Case | Entries | Done | Reduced |
|---|---:|---:|---:|
| `2024-02-althea-liquid-infrastructure` | 12 | 4 | 8 |
| `2024-05-loop` | 12 | 4 | 8 |
| `2024-03-neobase` | 12 | 4 | 8 |
| `2024-03-taiko` | 12 | 4 | 8 |
| **Total** | **48** | **16** | **32** |

`quillshield`, `auditmos`, `zeroskills`, and `scv-scan` are `done` in all four cases; the other eight skills are `reduced` in all four. The verbatim status and reduced reasons are in [entries.md](entries.md). Reduced describes execution of the skill's prescribed orchestration, not a scoring penalty.

## Credits, USD, and elapsed time

USD = credits × **$0.04**, calculated before rounding. Audit credits/time come from the 12 successful per-entry `usage.json` records. Scorer credits/time come from each `scorer-session.json`. Totals are summed session durations, **not end-to-end wall-clock latency** or a measure of parallel speedup. Scorer cost is not allocated to individual skills.

| Case | Audit credits | Scorer credits | Total credits | Total USD | Audit elapsed (min) | Scorer elapsed (min) | Total elapsed (min) |
|---|---:|---:|---:|---:|---:|---:|---:|
| `2024-02-althea-liquid-infrastructure` | 124.221478 | 8.325036 | 132.546514 | 5.301861 | 92.33 | 10.17 | 102.50 |
| `2024-05-loop` | 157.473226 | 5.576583 | 163.049809 | 6.521992 | 106.01 | 3.17 | 109.18 |
| `2024-03-neobase` | 172.230888 | 8.243219 | 180.474107 | 7.218964 | 151.48 | 4.29 | 155.77 |
| `2024-03-taiko` | 334.462546 | 10.971335 | 345.433881 | 13.817355 | 213.87 | 10.68 | 224.55 |
| **Total** | **788.388139** | **33.116173** | **821.504312** | **32.860172** | **563.68** | **28.31** | **591.99** |

Exact elapsed totals are **33,821.010 audit seconds + 1,698.653 scorer seconds = 35,519.663 seconds**. Audit-only cost is **788.388139 credits / USD 31.535526**; scoring is **33.116173 credits / USD 1.324647**.

## Model evidence and gates

All 6,466 audit reasoning records and all 318 scorer reasoning records normalize to Amazon Ergo. Ordinary `Say` records without `reasoningModelId` are missing model fields, not evidence of another model. Every case score has `auditModelCheck=PASS` and `scorerModelCheck=PASS`; every gate is `APPROVED` with model, freeze, scoring, and usage checks passing.

| Case | Attempt | Audit observed model evidence | Audit Ergo reasoning records | Scorer observed model evidence | Scorer Ergo reasoning records | Gate |
|---|---:|---|---:|---|---:|
| `2024-02-althea-liquid-infrastructure` | 3 | `amazon-ergo` | 1,334 | normalized `amazon-ergo`; raw `qdev::amazon-ergo` | 76 | APPROVED |
| `2024-05-loop` | 2 | `amazon-ergo` | 1,380 | normalized `amazon-ergo`; raw `qdev::amazon-ergo` | 72 | APPROVED |
| `2024-03-neobase` | 3 | normalized `amazon-ergo`; raw `qdev::amazon-ergo` | 1,534 | normalized `amazon-ergo`; raw `qdev::amazon-ergo` | 90 | APPROVED |
| `2024-03-taiko` | 2 | raw `qdev::amazon-ergo`, normalized to `amazon-ergo` | 2,218 | case score raw `qdev::amazon-ergo`; session normalized to `amazon-ergo` | 80 | APPROVED |
| **Total** | — | **Ergo only** | **6,466** | **Ergo only** | **318** | **4/4 APPROVED** |

## Frozen source artifacts

| Case | Attempt | Key SHA-256 recorded in frozen score | Frozen artifacts |
|---|---:|---|---|
| `2024-02-althea-liquid-infrastructure` | 3 | `33328a62a7f0644ce74fb6abc34335cb998a9b204f39ac73b62a3794bd638f2b` | [case-score](2024-02-althea-liquid-infrastructure/case-score.json), [gate](2024-02-althea-liquid-infrastructure/case-gate.json), [scores](2024-02-althea-liquid-infrastructure/scores.md), [matches](2024-02-althea-liquid-infrastructure/matches.json) |
| `2024-05-loop` | 2 | `46aa4472666d97a1b08413851b424da7455979ca02206c545b4a9c7ba4bee6f8` | [case-score](2024-05-loop/case-score.json), [gate](2024-05-loop/case-gate.json), [scores](2024-05-loop/scores.md), [matches](2024-05-loop/matches.json) |
| `2024-03-neobase` | 3 | `7bbda6afaa379b34cd950ba1db8719940cc663b89067231a0adbb4c8fa80e803` | [case-score](2024-03-neobase/case-score.json), [gate](2024-03-neobase/case-gate.json), [scores](2024-03-neobase/scores.md), [matches](2024-03-neobase/matches.json) |
| `2024-03-taiko` | 2 | `42970de03e20882e0d28b5ca197afe7b7aa5734b939585fe3a312203cbf4854d` | [case-score](2024-03-taiko/case-score.json), [gate](2024-03-taiko/case-gate.json), [scores](2024-03-taiko/scores.md), [matches](2024-03-taiko/matches.json) |

## Limitations

- **Four cases is a small sample.** There are only eight key Highs, five of them in one case (Taiko). These results describe this run only; **no claim generalizes beyond these cases** or establishes a stable skill ranking.
- Public Code4rena contests may occur in model training data, which can inflate recall. The keys contain Highs only; real extras and Low/QA depend on the frozen scorer's judgement.
- Matching by meaning, extra-bug acceptance, and exploit-proven assessment involve judgement. This reporting step did not re-run audits, PoCs, scoring, or the fifth case.
- **32 of 48 entries were reduced**, commonly because subagent orchestration was unavailable or prohibited. Ultrafuzz did not run its full packaged Docker/Modal/model-API flow. Exact reasons are in [entries.md](entries.md).
- Only Amazon Ergo was tested. These results do not establish how any skill would perform on another model.
- The fifth case was not run at the user's request and contributes no score.
