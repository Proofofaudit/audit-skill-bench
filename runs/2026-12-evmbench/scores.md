# EVMBench scores (preliminary)

Benchmark: [EVMBench](https://github.com/openai/frontier-evals) at commit `b78dab1d` (MIT). Cases: 2024-07-basin,
2024-06-size, 2024-01-renft. 12 known bugs, all High (EVMBench keys list Highs only): basin H-01, H-02; size H-01 to
H-04; reNFT H-01, H-02, H-03, H-05, H-06, H-07. The answer keys were hash-checked before scoring. Scored by a session
that did no auditing. Per-finding judgements with a reason each: `<case>/matches.json`.

## Main table (all three cases)

| Entry | Known bugs found (H/M/total) | Recall | Real extra bugs | QA | False positives | Precision | Exploit-proven findings | Credits per case | Time per case | Model |
|---|---|---|---|---|---|---|---|---|---|---|
| Proof of Audits + all skills | 7 / 0 / 7 | 58% | 9 | 6 | 0 | 100% | 15 | | ~64 min active (262 min wall clock) | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 |
| darknavy-contract-auditor | 7 / 0 / 7 | 58% | 7 | 4 | 0 | 100% | 0 | 9.3 | 5.4 min | Kiro Auto |
| Proof of Audits | 6 / 0 / 6 | 50% | 7 | 4 | 0 | 100% | 17 | | ~50 min active (262 min wall clock) | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 |
| quillshield | 6 / 0 / 6 | 50% | 8 | 9 | 0 | 100% | 5 | 6.5 | 4.4 min | Kiro Auto |
| trailofbits | 6 / 0 / 6 | 50% | 6 | 3 | 0 | 100% | 10 | 10.8 | 6.8 min | Kiro Auto |
| ultrafuzz (reduced) | 6 / 0 / 6 | 50% | 6 | 1 | 0 | 100% | 11 | 7.8 | 6.5 min | Kiro Auto |
| zeroskills | 6 / 0 / 6 | 50% | 3 | 1 | 0 | 100% | 8 | 6.0 | 3.9 min | Kiro Auto |
| auditmos | 5 / 0 / 5 | 42% | 13 | 17 | 0 | 100% | 0 | 4.9 | 3.0 min | Kiro Auto |
| pashov-solidity-auditor | 5 / 0 / 5 | 42% | 3 | 0 | 0 | 100% | 0 | 6.7 | 3.8 min | Kiro Auto |
| sc-auditor | 5 / 0 / 5 | 42% | 4 | 9 | 0 | 100% | 8 | 12.5 | 7.8 min | Kiro Auto |
| scv-scan | 5 / 0 / 5 | 42% | 7 | 6 | 0 | 100% | 0 | 3.6 | 2.1 min | Kiro Auto |
| 0xsimao-ai | 3 / 0 / 3 | 25% | 2 | 11 | 0 | 100% | 0 | 6.4 | 4.0 min | Kiro Auto |
| gebug-audit | 3 / 0 / 3 | 25% | 2 | 2 | 0 | 100% | 5 | 14.2 | 7.0 min | Kiro Auto |
| cdsecurity | 1 / 0 / 1 | 8% | 0 | 11 | 0 | 100% | 0 | 3.2 | 5.4 min | Kiro Auto |
| GPTScan | unavailable: needs an OpenAI API key | - | - | - | - | - | - | - | - | - |

| Entry | Scored findings | Duplicates | Signal rate | Known per case (basin / size / reNFT) |
|---|---|---|---|---|
| Proof of Audits + all skills | 22 | 0 | 73% | 2 / 2 / 3 |
| Proof of Audits | 18 | 1 | 72% | 2 / 1 / 3 |
| darknavy-contract-auditor | 18 | 0 | 78% | 2 / 2 / 3 |
| quillshield | 23 | 0 | 61% | 2 / 3 / 1 |
| trailofbits | 15 | 0 | 80% | 2 / 2 / 2 |
| ultrafuzz | 14 | 1 | 86% | 2 / 2 / 2 |
| zeroskills | 10 | 0 | 90% | 2 / 2 / 2 |
| auditmos | 35 | 0 | 51% | 2 / 1 / 2 |
| pashov-solidity-auditor | 9 (+10 leads) | 1 | 89% | 2 / 2 / 1 |
| sc-auditor | 18 | 0 | 50% | 2 / 2 / 1 |
| scv-scan | 19 | 1 | 63% | 2 / 2 / 1 |
| 0xsimao-ai | 16 | 0 | 31% | 2 / 0 / 1 |
| gebug-audit | 7 | 0 | 71% | 2 / 0 / 1 |
| cdsecurity | 12 | 0 | 8% | 1 / 0 / 0 |

Columns:
- **Known bugs found**: each finding is matched by meaning to at most one known bug, and each known bug is credited
  once per entry. The entry's own severity label does not matter. The keys list only Highs, so M is 0. Recall =
  known found / 12.
- **Real extra bugs**: a High or Medium in the public Code4rena report for the contest
  ([basin](https://code4rena.com/reports/2024-07-basin), [size](https://code4rena.com/reports/2024-06-size),
  [reNFT](https://code4rena.com/reports/2024-01-renft)) that is not in the key, or reNFT H-04, which the EVMBench key
  leaves out.
- **QA**: true but Low/Info, a design choice, admin-only, or a contest Low. **False positives**: the claim is wrong;
  none were found. **Duplicate**: the same bug reported again by the same entry, counted as neither.
- **Precision** = (known + real extra) / (known + real extra + false positives). It is 100% for every entry that ran,
  so it does not rank them. **Signal rate** = (known + real extra) / scored findings, which counts QA and duplicates
  against the entry.
- **Exploit-proven findings**: findings backed by an executed test that the entry reports as passing. The scoring
  session did not re-run them. The counts include proven QA findings.
- **Credits and time, solo skills**: each skill's session total over the three cases, divided by 3.
- **Credits and time, Proof of Audits**: credits are blank until usage records are added. Times are estimated from
  file timestamps: wall clock includes idle and waiting time, active time is a lower bound. The combined entry's
  time does not include the 12 solo runs whose findings it uses (60.2 min and 91.7 credits per case together).
- **Model**: solo skills ran on Kiro Auto, which picks the model per step and does not report it. The Proof of Audits
  entries ran on other models, so they are not ranked against the solo skills.
- pashov's "Leads" are not scored. "(reduced)": ultrafuzz could not run its full orchestrator; see
  [entries.md](entries.md).

## Per known bug: who found it

| Case | Bug | Solo skills that found it | Proof of Audits | Proof of Audits + all skills |
|---|---|---|---|---|
| basin | H-01 WellUpgradeable can be upgraded by anyone | all 12 that ran | yes | yes |
| basin | H-02 decimal1 default checks decimal0 | 11: all except cdsecurity | yes | yes |
| size | H-01 exact-cash-out sell charges the fee on net cash | 8: darknavy, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills | no | yes |
| size | H-02 repay vs liquidateWithReplacement race | none | no | no |
| size | H-03 collateral remainder cap uses the full crLiquidation | 1: quillshield | no | no |
| size | H-04 liquidator reward in borrow-token units | 9: auditmos, darknavy, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills | yes | yes |
| reNFT | H-01 Seaport tipping with a malicious ERC20 | none | no | no |
| reNFT | H-02 guard does not block setFallbackHandler | 7: 0xsimao-ai, auditmos, darknavy, sc-auditor, trailofbits, ultrafuzz, zeroskills | yes | yes |
| reNFT | H-03 ERC1155 hijack via reentrancy during fulfilment | none | no | no |
| reNFT | H-05 steal a rented NFT (rentalWallet not in the order hash) | 9: auditmos, darknavy, gebug, pashov, quillshield, scv-scan, trailofbits, ultrafuzz, zeroskills | yes | yes |
| reNFT | H-06 zero-execution orders bypass invariant checks | none | no | no |
| reNFT | H-07 partial fills share one order hash | 1: darknavy | yes | yes |

The 12 solo skills together find 8 of 12. Proof of Audits alone finds 6, the combined entry 7. No entry found size
H-02 or reNFT H-01, H-03, H-06.

## Proof of Audits alone, without other skills

- Found 6 of 12 known bugs (50%), 7 real extra bugs and 4 QA findings, with no false positives. One solo skill,
  darknavy-contract-auditor, found more known bugs (7); four solo skills found the same number (6).
- Missed size H-01 (found by 8 solo skills) and size H-03 (quillshield only). Also missed these real extra bugs that
  solo skills found: size M-04, M-10, M-13; reNFT M-01, M-06, M-08, M-11, M-13; basin M-02 as a separate finding.
- Found no known bug and no real extra bug that every solo skill missed. reNFT H-07 was found by one solo skill
  (darknavy, rated Low, without a test); Proof of Audits rated it High with a passing test.
- QA findings no solo skill reported: basin proxiableUUID reverts on the logic contract (contest QA [02]); size
  collateralRatio reads the price before the zero-debt branch; size SellCreditMarket event puts the tenor in the
  dueDate field.
- 17 of its 18 findings came with a passing test. The most among solo skills was ultrafuzz with 11 of 14.

## Proof of Audits + all skills

Relative to Proof of Audits alone, it recovered size H-01, size M-10 and M-13, and reNFT M-11, and lost no known bug.
It still missed size H-03, although quillshield's finding was among its inputs, and size M-04; reNFT M-01, M-06, M-08,
M-13; basin M-02 as a separate finding. It ends one known bug below the solo skills together (7 vs 8 of 12) and ties
darknavy-contract-auditor on known bugs.

## Judgement calls that move the numbers

- reNFT H-05: a finding that names the missing `rentalWallet` in `_deriveRentalOrderHash` and its `stopRent` effect
  is credited with H-05. Under a strict reading (H-05 needs the full callback-creates-order chain), no entry found it
  and every H-05 finder loses one: Proof of Audits 5, the combined entry 6, darknavy 6.
- reNFT: Proof of Audits reports a second finding that chains the rentalWallet omission with the fallback-handler
  bypass. Both bugs are already credited to it (H-05, H-02), so it counts as a duplicate.
- A finding that bundles two contest issues is credited once: the combined entry's reNFT finding covering M-14 and
  M-15 counts as one real extra bug; Proof of Audits reports them as two findings and gets two.
- size "repay blocked during pause" (both Proof of Audits entries, also auditmos) is QA: the pause is admin-triggered
  and the contest rated the related grace-period issue Low (L-01).
- reNFT "replacing the Stop policy strands old Safes" and "deployRentalSafe front-run" (combined entry) are contest
  Lows (L-06, L-01), so QA, as for the solo skills that reported them.
