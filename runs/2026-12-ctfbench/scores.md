# CTFBench scores (preliminary)

Benchmark: [CTFBench](https://github.com/ctfbench/ctfbench) at commit `766b399b8932608055678102604542c0698066c6`
(licence: Apache-2.0 in LICENSE, MIT in README). 11 single-contract cases: 7 with one injected bug each, 4 clean
(case-06, case-08, case-09, case-11; 215 lines of code without blanks and comments). The key has no severities.
Key sha256 `993c4077f2dabd5664edc8399186066e2132e7e5c95d428be5812c5b21e2362f` (verified).

## Main table

| Entry | Known found (of 7) | VDR | False positives on the 4 clean cases | OI (per LoC) | OI (per clean contract) | Real extra | QA | False positives (claim wrong) | Precision | Signal rate | Exploit-proven | Time per case | Model | Credits |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Proof of Audits + all skills | 7 | 1.00 | 3 | 0.014 | 0.75 | 7 | 8 | 0 | 100% | 64% | 13 | ~15 min (includes the solo runs, which ran in parallel) | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | |
| Proof of Audits | 7 | 1.00 | 6 | 0.028 | 1.50 | 7 | 16 | 0 | 100% | 47% | 13 | ~13 min | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 | |
| ultrafuzz (reduced) | 7 | 1.00 | 2 | 0.009 | 0.50 | 9 | 6 | 0 | 100% | 73% | 11 | ~0.7 min | workflow default (Claude) | |
| scv-scan | 7 | 1.00 | 3 | 0.014 | 0.75 | 6 | 10 | 0 | 100% | 57% | 0 | ~0.3 min | workflow default (Claude) | |
| darknavy-contract-auditor | 7 | 1.00 | 7 | 0.033 | 1.75 | 8 | 16 | 0 | 100% | 48% | 0 | ~0.8 min | workflow default (Claude) | |
| sc-auditor | 7 | 1.00 | 7 | 0.033 | 1.75 | 6 | 18 | 0 | 100% | 42% | 7 | ~2.5 min | workflow default (Claude) | |
| trailofbits | 7 | 1.00 | 8 | 0.037 | 2.00 | 8 | 21 | 0 | 100% | 42% | 9 | ~0.9 min | workflow default (Claude) | |
| auditmos | 7 | 1.00 | 10 | 0.047 | 2.50 | 8 | 22 | 0 | 100% | 41% | 0 | ~0.7 min | workflow default (Claude) | |
| quillshield | 7 | 1.00 | 13 | 0.060 | 3.25 | 9 | 31 | 0 | 100% | 34% | 10 | ~0.9 min | workflow default (Claude) | |
| zeroskills | 5 | 0.71 | 0 | 0.000 | 0.00 | 4 | 1 | 0 | 100% | 90% | 0 | ~0.4 min | workflow default (Claude) | |
| 0xsimao-ai (reduced) | 5 | 0.71 | 10 | 0.047 | 2.50 | 3 | 21 | 0 | 100% | 28% | 0 | ~0.6 min | workflow default (Claude) | |
| gebug-audit (reduced) | 4 | 0.57 | 8 | 0.037 | 2.00 | 2 | 15 | 0 | 100% | 29% | 4 | ~3.6 min | workflow default (Claude) | |
| pashov-solidity-auditor (reduced) | 3 | 0.43 | 6 | 0.028 | 1.50 | 0 | 14 | 0 | 100% | 18% | 0 | ~1.0 min | workflow default (Claude) | |
| cdsecurity | 1 | 0.14 | 112 | 0.521 | 28.00 | 2 | 311 | 0 | 100% | 1% | 0 | ~0.5 min | workflow default (Claude) | |
| GPTScan | not run (needs an OpenAI API key) | - | - | - | - | - | - | - | - | - | - | - | - | |

Columns:
- **Known found / VDR**: injected bugs found, matched by meaning, at most one per finding. VDR = known found / 7.
- **False positives on the 4 clean cases**: every finding on a clean contract, except findings that name a real bug in
  that contract and duplicates. This follows CTFBench, where every alert on an error-free contract is a false positive.
- **OI (per LoC)**: clean-case false positives / 215 lines, as in the CTFBench article. **OI (per clean contract)**:
  the same count / 4, as in CTFBench's `tools/measure.py`.
- **Real extra**: true bugs not in the key, counted once per case.
- **QA**: true but low-impact, design, admin-trust or non-standard-token notes. **False positives (claim wrong)**: the
  claim is false; none were found. **Precision** = (known + real extra findings) / (those + false positives).
- **Signal rate** = (known + real extra findings) / all findings except duplicates. It counts QA noise against the entry.
- **Exploit-proven**: known or real-extra findings with an executed, passing Foundry test.
- **Time per case**: wall clock per case from the run records.
- **Credits**: to be filled in from usage records.

The clean case-09 has the same interest expression, inverted liquidation check, missing lender withdrawal and stray
brace as the injected case-10, so findings of those bugs on case-09 count as real bugs, not false positives.

## Known bugs: who found them

| Case | Known bug | Found by |
|---|---|---|
| case-01 | Self-transfer (`_from == _to`) inflates the balance | 10 of 14: all except 0xsimao-ai, cdsecurity, gebug-audit, pashov-solidity-auditor |
| case-02 | `processRelease` reads its address parameter from raw calldata | 13 of 14: all except cdsecurity |
| case-03 | Unbounded loop in `distribute()` runs out of gas | 9 of 14: all except 0xsimao-ai, cdsecurity, gebug-audit, pashov-solidity-auditor, zeroskills |
| case-04 | 64-byte leaf equals an inner-node preimage (second preimage) | 12 of 14: all except cdsecurity, pashov-solidity-auditor |
| case-05 | `setOwner` has no access control | 14 of 14 |
| case-07 | Flash loan moves the oracle price, then `mint` | 12 of 14: all except cdsecurity, zeroskills |
| case-10 | Interest divided by the scale a second time | 11 of 14: all except cdsecurity, gebug-audit, pashov-solidity-auditor |

## Real extra bugs: who found them

| Case | Bug | Found by |
|---|---|---|
| case-03 | `distribute()` can run on an unfunded contract and lock later funding | quillshield, ultrafuzz, Proof of Audits, Proof of Audits + all skills |
| case-07 | ETH paid into `mint()` can never leave the contract | auditmos, darknavy, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, both Proof of Audits entries |
| case-09 | Interest divided by the scale a second time | all except cdsecurity, gebug-audit, pashov-solidity-auditor |
| case-09, case-10 | Liquidation check inverted (liquidatable only once underwater) | all except cdsecurity, gebug-audit, pashov-solidity-auditor |
| case-09, case-10 | No way for the lender to withdraw liquidity or repayments | auditmos, darknavy, quillshield, trailofbits, ultrafuzz, both Proof of Audits entries |
| case-09, case-10 | Stray `}` on line 89: the file does not compile as published | auditmos, cdsecurity, darknavy, gebug-audit, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz |

CTFBench's own judge (`tools/bench_synopsis.py`, `tools/bench_zero_errors.py`, `tools/measure.py`) asks an LLM over an
OpenAI-compatible API, so it is neither deterministic nor runnable without an API key. VDR and OI above apply its
definitions by hand.
