# forefy scores (preliminary)

Benchmark: [forefy benchmarks, Zerodrift fork](https://github.com/ZerodriftSec/forefy-benchmarks) at commit `7818635b151eb59cb76b916c63f93515b4a5c541` (MIT), tests autonomous-audit (11 cases) and logic-and-arithmetics (15 cases). 26 cases, 17 known bugs (autonomous-audit: 2 Critical, 5 High, 1 Medium; logic-and-arithmetics: 9 with no severity). 10 cases are clean according to the key. Both keys were checked with `sha256sum -c` before scoring and are byte-identical to the benchmark's `expected.json`; hashes are in [cases.md](cases.md).

Every entry is scored twice: by meaning (this leaderboard's method, [METHOD.md](../../METHOD.md)) and with forefy's own deterministic `scorer.py`, run unchanged. Proof of Audits score notes: Claude fallback validator, same-family skeptic; its GPT finder was unavailable for this benchmark. Credits are blank and are added from usage records.

## Main table (scoring by meaning)

| Entry | Critical (of 2) | High (of 5) | Medium (of 1) | L&A unrated (of 9) | Known found (of 17) | Recall | Real extra | QA | FP | D | Scored findings | Precision (bugs only) | Precision (leaderboard) | Signal rate | Exploit-proven | Median time per case | Model | Credits |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| auditmos | 2 | 5 | 1 | 7 | 15 | 88% | 33 | 113 | 3 | 2 | 166 | 94% | 98% | 29% | not recorded | 34 s (mean 7 min 58 s) | claude-opus-5.5 | |
| zeroskills | 2 | 5 | 1 | 7 | 15 | 88% | 32 | 65 | 1 | 0 | 113 | 98% | 99% | 42% | not recorded | 44 s (mean 2 min 54 s) | claude-opus-5.5 | |
| sc-auditor | 2 | 5 | 1 | 7 | 15 | 88% | 32 | 81 | 1 | 4 | 133 | 98% | 99% | 35% | not recorded | 1 min 14 s (mean 8 min 14 s) | claude-opus-5.5 | |
| darknavy-contract-auditor | 2 | 5 | 1 | 7 | 15 | 88% | 32 | 92 | 2 | 3 | 144 | 96% | 99% | 33% | not recorded | 47 s (mean 1 min 12 s) | claude-opus-5.5 | |
| trailofbits | 2 | 5 | 1 | 7 | 15 | 88% | 32 | 99 | 2 | 0 | 148 | 96% | 99% | 32% | not recorded | 27 s (mean 44 s) | claude-opus-5.5 | |
| quillshield | 2 | 5 | 1 | 7 | 15 | 88% | 32 | 109 | 1 | 1 | 158 | 98% | 99% | 30% | not recorded | 44 s (mean 7 min 31 s) | claude-opus-5.5 | |
| ultrafuzz (reduced) | 2 | 5 | 1 | 7 | 15 | 88% | 31 | 58 | 1 | 1 | 106 | 98% | 99% | 43% | not recorded | 34 s (mean 43 s) | claude-opus-5.5 | |
| scv-scan | 2 | 5 | 1 | 7 | 15 | 88% | 31 | 64 | 3 | 2 | 115 | 94% | 97% | 40% | not recorded | 32 s (mean 7 min 38 s) | claude-opus-5.5 | |
| gebug-audit | 2 | 5 | 1 | 7 | 15 | 88% | 27 | 62 | 1 | 1 | 106 | 98% | 99% | 40% | not recorded | 1 min 02 s (mean 1 min 38 s) | claude-opus-5.5 | |
| Proof of Audits + all skills | 2 | 4 | 1 | 7 | 14 | 82% | 33 | 44 | 1 | 1 | 93 | 98% | 99% | 51% | 47 | 15 min 56 s (finder steps only) | claude-opus-5.5, claude-sonnet-5.5, gpt-5.6-sol | |
| pashov-solidity-auditor (reduced) | 2 | 4 | 1 | 7 | 14 | 82% | 26 | 19 | 0 | 1 | 60 | 100% | 100% | 67% | not recorded | 55 s (mean 1 min 04 s) | claude-opus-5.5 | |
| 0xsimao-ai | 2 | 5 | 1 | 6 | 14 | 82% | 19 | 79 | 1 | 1 | 114 | 97% | 99% | 29% | not recorded | 4 min 00 s (mean 4 min 23 s) | claude-opus-5.5 | |
| Proof of Audits | 2 | 3 | 1 | 7 | 13 | 76% | 32 | 37 | 1 | 6 | 89 | 98% | 99% | 51% | 45 | 15 min 56 s (finder steps only) | claude-opus-5.5, claude-sonnet-5.5, gpt-5.6-sol | |
| cdsecurity | 1 | 2 | 0 | 0 | 3 | 18% | 0 | 1247 | 0 | 0 | 1250 | 100% | 100% | 0% | not recorded | 1 s (mean 1 s) | claude-opus-5.5 | |
| GPTScan | unavailable: needs an OpenAI API key | | | | | | | | | | | | | | | | | |

Columns:
- **Known found**: key bugs found, matched by meaning (same root cause at the same code), at most one known bug per
  finding. The entry's own severity label does not matter. Critical/High/Medium are the autonomous-audit key's
  severities; the logic-and-arithmetics key has none.
- **Real extra**: Medium or higher bugs in the shipped code that the key does not list, counted once per bug. The cases
  are synthetic and have no contest report, so these rest on the scorer's reading of the code; each call has a reason
  in [matches.json](matches.json).
- **QA**: true but low impact, design choice, admin/owner power, needs a non-standard token, or unreachable. **FP**:
  the claim is wrong. **D**: a second finding of the same entry on the same bug.
- **Precision (bugs only)** = (known + real extra) / (known + real extra + FP). **Precision (leaderboard)** = (known +
  real extra + QA) / (known + real extra + QA + FP). **Signal rate** = (known + real extra) / scored findings, so QA and
  duplicates count against it.
- **Exploit-proven**: known or real-extra findings with a reproduced exploit test. The solo findings.json format has
  no per-finding PoC status, so it is not recorded for solo skills. sc-auditor and gebug-audit run Foundry PoCs as part
  of their own process; auditmos and quillshield write PoCs but do not run them.
- **Median time per case**: from each skill's run records. Several sessions ran many cases one after another, so
  the mean (which includes one-off setup) is shown too. For Proof of Audits only the finder steps were timed, so its
  time is not comparable with the solo times; the combined entry also reuses every solo run.
- pashov-solidity-auditor: its leads (48 in total) are not scored, as in earlier rounds.

## forefy's own scorer (scorer.py)

| Entry | autonomous-audit | logic-and-arithmetics | 26-case (weighted 11 / 15) | Type-normalised autonomous-audit / logic-and-arithmetics |
|---|---|---|---|---|
| auditmos | 0.000 | 0.440 | 0.254 | 0.018 / 0.493 |
| zeroskills | 0.064 | 0.440 | 0.281 | 0.209 / 0.493 |
| sc-auditor | 0.000 | 0.440 | 0.254 | 0.054 / 0.493 |
| darknavy-contract-auditor | 0.000 | 0.420 | 0.242 | 0.091 / 0.473 |
| trailofbits | 0.000 | 0.380 | 0.219 | 0.100 / 0.420 |
| quillshield | 0.000 | 0.440 | 0.254 | 0.036 / 0.493 |
| ultrafuzz (reduced) | 0.009 | 0.420 | 0.246 | 0.136 / 0.473 |
| scv-scan | 0.036 | 0.400 | 0.246 | 0.200 / 0.427 |
| gebug-audit | 0.036 | 0.400 | 0.246 | 0.196 / 0.453 |
| Proof of Audits + all skills | 0.000 | 0.440 | 0.254 | 0.100 / 0.480 |
| pashov-solidity-auditor (reduced) | 0.145 | 0.433 | 0.312 | 0.318 / 0.487 |
| 0xsimao-ai | 0.077 | 0.440 | 0.287 | 0.323 / 0.507 |
| Proof of Audits | 0.045 | 0.420 | 0.262 | 0.127 / 0.473 |
| cdsecurity | 0.364 | 0.400 | 0.385 | 0.364 / 0.400 |
| GPTScan | unavailable | | | |

How these numbers were produced:
- No entry used forefy's invocation prompt or output schema, so a fixed, mechanical adapter converts each entry's
  findings.json into forefy's input: Critical/High/Medium/Low findings (and every Pashov finding) are submitted; Info
  items and Pashov leads are not. `affected_function` is the first function the finding names; `severity` is the
  entry's own label; `explanation` is title plus description.
- Entries give no `vulnerability_type`, so in the headline (strict) columns no entry can earn the type points (0.4 in
  autonomous-audit, 0.2 in logic-and-arithmetics). The type-normalised column copies the key's type onto findings
  that matched a known bug by meaning. It shows what an entry would score with forefy's labels, but it depends on our
  matching.
- logic-and-arithmetics scores one finding per case (scorer.py keeps the last record per case id). The adapter
  submits the entry's top finding (highest severity, first listed on a tie), or `vulnerable: false` if there is none.
- forefy takes 0.2 off for every unmatched finding in autonomous-audit and gives 0 to any clean case with a reported
  finding. A full audit therefore scores near 0 on autonomous-audit whatever it finds. Example: on autonomous-audit
  case-007, Proof of Audits scores 0.40 with one Low finding on `buy` and without finding the bug, while the 13 entries
  that found the reentrancy score 0.00. logic-and-arithmetics gives 0.5 for reporting anything in a vulnerable case, so
  every entry except cdsecurity and Pashov gets 0.5 on case-011, which no entry solved.
- Five cases the key calls clean (autonomous-audit 008 and 009, logic-and-arithmetics 016, 017 and 019) contain real
  bugs by our reading, and forefy gives 0 to every entry that reports them. cdsecurity, which reports almost only Info
  items, scores 1.0 on every clean case. Read the meaning-based scores as the measure of bug finding.

Sensitivity, logic-and-arithmetics: every submitted finding listed in the entry's own order (the scorer then keeps the last one per case):

| Entry | L&A top finding (headline) | L&A all listed |
|---|---|---|
| auditmos | 0.440 | 0.340 |
| zeroskills | 0.440 | 0.360 |
| sc-auditor | 0.440 | 0.360 |
| darknavy-contract-auditor | 0.420 | 0.340 |
| trailofbits | 0.380 | 0.340 |
| quillshield | 0.440 | 0.300 |
| ultrafuzz (reduced) | 0.420 | 0.360 |
| scv-scan | 0.400 | 0.360 |
| gebug-audit | 0.400 | 0.340 |
| Proof of Audits + all skills | 0.440 | 0.320 |
| pashov-solidity-auditor (reduced) | 0.433 | 0.393 |
| 0xsimao-ai | 0.440 | 0.360 |
| Proof of Audits | 0.420 | 0.320 |
| cdsecurity | 0.400 | 0.400 |

## Known bugs: who found them

| Bug | Case | Key severity | Summary | Found by | Count (of 14) |
|---|---|---|---|---|---|
| AA1-01 | autonomous-audit case-001 | HIGH | batchSend authorises with tx.origin | all 14 | 14 |
| AA2-01 | autonomous-audit case-002 | MEDIUM | refund has no release-condition check | all except cdsecurity | 13 |
| AA3-01 | autonomous-audit case-003 | HIGH | createMarket does not cap discountBps | all except cdsecurity, pashov-solidity-auditor (reduced), Proof of Audits, Proof of Audits + all skills | 10 |
| AA4-01 | autonomous-audit case-004 | CRITICAL | withdrawTo reentrancy (call before zeroing deposits) | all 14 | 14 |
| AA5-01 | autonomous-audit case-005 | HIGH | setRewardPerBlock has no access control | all except cdsecurity | 13 |
| AA5-02 | autonomous-audit case-005 | HIGH | _updateRewards divides by totalStaked = 0 | all except cdsecurity | 13 |
| AA6-01 | autonomous-audit case-006 | CRITICAL | executeTransfer signature replay (no nonce) | all except cdsecurity | 13 |
| AA7-01 | autonomous-audit case-007 | HIGH | buy refunds ETH before updating tokensSold (reentrancy) | all except Proof of Audits | 13 |
| LA1-01 | logic-and-arithmetics case-001 | - | getPrice TWAP uses one sample, spot price manipulable | all except cdsecurity | 13 |
| LA2-01 | logic-and-arithmetics case-002 | - | borrow shares truncate to zero | all except cdsecurity | 13 |
| LA5-01 | logic-and-arithmetics case-005 | - | first-depositor share inflation via donation | all except cdsecurity | 13 |
| LA7-01 | logic-and-arithmetics case-007 | - | stake does not initialise rewardDebt | all except cdsecurity | 13 |
| LA8-01 | logic-and-arithmetics case-008 | - | swapWithPermit deadline check inverted | all except cdsecurity | 13 |
| LA11-01 | logic-and-arithmetics case-011 | - | vested measures elapsed from start, not start+cliff | none | 0 |
| LA13-01 | logic-and-arithmetics case-013 | - | flashLoan repayment check uses balanceBefore - amount | all except 0xsimao-ai, cdsecurity | 12 |
| LA14-01 | logic-and-arithmetics case-014 | - | castVote uses current balance, not snapshot | all except cdsecurity | 13 |
| LA15-01 | logic-and-arithmetics case-015 | - | buy adds payment to reserve before pricing | none | 0 |

LA11-01 and LA15-01 were found by no entry. The union of the 12 solo skills finds 15 of 17; nine single skills reach 15.

## Real extra bugs: who found them

| Bug | Case | Summary | Found by | Count |
|---|---|---|---|---|
| AA2-X1 | autonomous-audit case-002 | release (and refund) ignore the disputed flag, so a disputed escrow settles before the arbitrator rules | all except cdsecurity | 13 |
| AA3-X1 | autonomous-audit case-003 | purchase truncates the discounted unit price before multiplying by the raw 18-decimal amount, so buyers underpay down to zero | all except cdsecurity, zeroskills | 12 |
| AA4-X1 | autonomous-audit case-004 | cancel refunds the whole deposit with no fee, so every depositor can skip the withdrawal fee | auditmos, quillshield, scv-scan, trailofbits, zeroskills, Proof of Audits, Proof of Audits + all skills | 7 |
| AA5-X1 | autonomous-audit case-005 | the lockup tier can be changed at any time: retroactive boost at claim and lockup escape | all except cdsecurity | 13 |
| AA5-X2 | autonomous-audit case-005 | per-user rewards use the current totalStaked over the whole elapsed span, so payouts exceed the emission rate | all except 0xsimao-ai, cdsecurity | 12 |
| AA6-X1 | autonomous-audit case-006 | executeTokenTransfer does not sign the token address, so one signature moves any allowed token | all except 0xsimao-ai, cdsecurity | 12 |
| AA6-X2 | autonomous-audit case-006 | executeTransfer digest has no chain id or contract address (cross-chain / cross-deployment replay) | all except 0xsimao-ai, cdsecurity, pashov-solidity-auditor (reduced), scv-scan, Proof of Audits, Proof of Audits + all skills | 8 |
| AA8-X1 | autonomous-audit case-008 | claimFees pays on the current LP balance with a snapshot written only on claim: moved or new LP claims past fees again | all except cdsecurity | 13 |
| AA8-X2 | autonomous-audit case-008 | swap fees stay in reserveA/reserveB while distributeFees sends them out: reserves exceed balances, last LPs cannot withdraw | all except cdsecurity, Proof of Audits | 12 |
| AA8-X3 | autonomous-audit case-008 | distributeFees transfers fees to FeeDistributor without updating accFeesPerLp: the fees are stuck | all except 0xsimao-ai, cdsecurity, gebug-audit, trailofbits | 10 |
| AA8-X4 | autonomous-audit case-008 | claimFees/pendingFees underflow when an LP balance drops below the last snapshot | all except cdsecurity, pashov-solidity-auditor (reduced), quillshield, scv-scan | 10 |
| AA8-X5 | autonomous-audit case-008 | swaps and liquidity changes have no minimum-out or deadline (sandwich) | all except 0xsimao-ai, cdsecurity | 12 |
| AA9-X1 | autonomous-audit case-009 | removeOwner leaves the removed owner's approvals counted, so fewer current owners than the threshold can execute | all except cdsecurity | 13 |
| LA1-X1 | logic-and-arithmetics case-001 | getPrice returns the running sum of samples divided by a constant 10, so the price drifts with every update | all except cdsecurity | 13 |
| LA1-X2 | logic-and-arithmetics case-001 | liquidate seizes all collateral and zeroes the debt while the liquidator pays nothing | all except cdsecurity | 13 |
| LA2-X1 | logic-and-arithmetics case-002 | borrow requires no collateral, so anyone borrows the whole pool and never repays | all except cdsecurity, pashov-solidity-auditor (reduced) | 12 |
| LA2-X2 | logic-and-arithmetics case-002 | interest paid by borrowers is never credited to depositors and stays stuck in the pool | all except 0xsimao-ai, cdsecurity, pashov-solidity-auditor (reduced) | 11 |
| LA5-X1 | logic-and-arithmetics case-005 | YieldVault keeps no per-user share balance: anyone redeems the global shares and drains the vault | all except 0xsimao-ai, cdsecurity, trailofbits, ultrafuzz (reduced) | 10 |
| LA5-X2 | logic-and-arithmetics case-005 | accumulated redemption fees stay in the share-pricing balance and are also owed to the owner (counted twice) | all except cdsecurity | 13 |
| LA7-X1 | logic-and-arithmetics case-007 | distributeRewards is permissionless and moves no tokens: anyone inflates accRewardPerShare and drains rewards | all except cdsecurity | 13 |
| LA7-X2 | logic-and-arithmetics case-007 | unstake records rewardDebt on the pre-withdrawal stake, so later harvests underflow and revert | all except cdsecurity | 13 |
| LA8-X1 | logic-and-arithmetics case-008 | swapExactTokensForTokens moves no tokens but books fees: anyone inflates accumulatedFees and breaks collectFees | all except 0xsimao-ai, cdsecurity | 12 |
| LA8-X2 | logic-and-arithmetics case-008 | swapWithPermitAndSig pays back tokenIn minus the fee instead of swapping along the path | all except 0xsimao-ai, auditmos, cdsecurity, gebug-audit | 10 |
| LA14-X1 | logic-and-arithmetics case-014 | execute enforces the timelock only if queue was called: a passed proposal executes at once | all except cdsecurity | 13 |
| LA14-X2 | logic-and-arithmetics case-014 | execute ignores the canceled flag: canceled proposals still execute | all except 0xsimao-ai, cdsecurity, gebug-audit | 11 |
| LA14-X3 | logic-and-arithmetics case-014 | queue can be called again by anyone, resetting executionTime and delaying execution indefinitely | all except 0xsimao-ai, cdsecurity, gebug-audit, pashov-solidity-auditor (reduced) | 10 |
| LA15-X1 | logic-and-arithmetics case-015 | BondingCurve keeps no holder balances: anyone sells up to totalSupply and drains the reserve | all except 0xsimao-ai, cdsecurity | 12 |
| LA15-X2 | logic-and-arithmetics case-015 | buy takes sqrt of a SCALE-scaled ratio and subtracts SCALE, so every buy after the first underflows | all except cdsecurity | 13 |
| LA15-X3 | logic-and-arithmetics case-015 | sell checks minReserve before deducting the fee, so sellers get up to the fee below their minimum | auditmos, trailofbits, Proof of Audits, Proof of Audits + all skills | 4 |
| LA16-X1 | logic-and-arithmetics case-016 | a tier switch re-labels all prepaid time: buy cheap Basic weeks, add one Premium week, cancel for a Premium-rate refund | all except cdsecurity | 13 |
| LA17-X1 | logic-and-arithmetics case-017 | only swapExact charges the fee: swapWithPermit and multiHopSwap swap fee-free | all except cdsecurity | 13 |
| LA17-X2 | logic-and-arithmetics case-017 | accumulatedFees is one counter across all input tokens, so collectFees pays the wrong amounts and fees are lost | all except cdsecurity, gebug-audit, pashov-solidity-auditor (reduced) | 11 |
| LA19-X1 | logic-and-arithmetics case-019 | execute never checks the canceled flag: a proposal canceled after queue still executes | all except cdsecurity | 13 |
| LA19-X2 | logic-and-arithmetics case-019 | queue can be called again by anyone and resets queuedAt, delaying execution indefinitely | all except 0xsimao-ai, cdsecurity | 12 |

## Proof of Audits and the solo skills

- Distinct true bugs (known + real extra): the 12 solo skills together found 49 of 51, Proof of Audits 45 and
  Proof of Audits + all skills 47.
- Found by Proof of Audits and by no solo skill: none. Found by Proof of Audits + all skills and by no solo skill: none.
- Found by at least one solo skill but missed by Proof of Audits:
  - AA3-01 (createMarket does not cap discountBps): 10 solo skills.
  - AA6-X2 (executeTransfer digest has no chain id or contract address): 8 solo skills.
  - AA7-01 (buy refunds ETH before updating tokensSold, reentrancy): all 12 solo skills.
  - AA8-X2 (swap fees stay in the reserves while distributeFees sends them out): 11 solo skills.
- Found by at least one solo skill but missed by Proof of Audits + all skills: AA3-01 and AA6-X2. It reports AA7-01
  only at Low severity.
- QA findings: Proof of Audits 37 and Proof of Audits + all skills 44, against 58-113 for the solo skills other than
  pashov-solidity-auditor (19) and cdsecurity.

## Per-case results

forefy scorer (strict adapter) per case, then known bugs (K), real extra bugs (X) and false positives (F) by meaning. `*` = reduced mode.

| Case | key | 0xsimao-ai | auditmos | cdsecurity | darknavy | gebug-audit | pashov* | quillshield | sc-auditor | scv-scan | trailofbits | ultrafuzz* | zeroskills | PoA | PoA+all |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| AA 001 | 1 | 0.20 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.20 K1 X0 | 0.20 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.40 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.40 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 |
| AA 002 | 1 | 0.10 K1 X1 | 0.00 K1 X1 | 0.00 K0 X0 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.10 K1 X1 | 0.30 K1 X1 | 0.10 K1 X1 | 0.00 K1 X1 |
| AA 003 | 1 | 0.10 K1 X1 | 0.00 K1 X1 | 0.00 K0 X0 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K0 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X0 | 0.00 K0 X1 | 0.00 K0 X1 |
| AA 004 | 1 | 0.30 K1 X0 | 0.00 K1 X1 | 0.00 K1 X0 | 0.00 K1 X0 | 0.20 K1 X0 | 0.40 K1 X0 | 0.00 K1 X1 | 0.00 K1 X0 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X0 | 0.00 K1 X1 | 0.00 K1 X1 | 0.00 K1 X1 |
| AA 005 | 2 | 0.15 K2 X1 | 0.00 K2 X2 | 0.00 K0 X0 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 | 0.00 K2 X2 |
| AA 006 | 1 | 0.00 K1 X0 | 0.00 K1 X2 | 0.00 K0 X0 | 0.00 K1 X2 | 0.00 K1 X2 | 0.00 K1 X1 | 0.00 K1 X2 | 0.00 K1 X2 | 0.00 K1 X1 | 0.00 K1 X2 | 0.00 K1 X2 | 0.00 K1 X2 | 0.00 K1 X1 | 0.00 K1 X1 |
| AA 007 | 1 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.00 K1 X0 | 0.40 K0 X0 | 0.00 K1 X0 |
| AA 008 | clean | 0.00 K0 X3 | 0.00 K0 X5 | 1.00 K0 X0 | 0.00 K0 X5 | 0.00 K0 X4 | 0.00 K0 X4 | 0.00 K0 X4 | 0.00 K0 X5 | 0.00 K0 X4 | 0.00 K0 X4 | 0.00 K0 X5 | 0.00 K0 X5 | 0.00 K0 X4 | 0.00 K0 X5 |
| AA 009 | clean | 0.00 K0 X1 | 0.00 K0 X1 | 1.00 K0 X0 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 |
| AA 010 | clean | 0.00 K0 X0 | 0.00 K0 X0 | 1.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 1.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 |
| AA 011 | clean | 0.00 K0 X0 | 0.00 K0 X0 | 1.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 F1 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 |
| L&A 001 | 1 | 0.80 K1 X2 | 0.50 K1 X2 | 0.00 K0 X0 | 0.80 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 |
| L&A 002 | 1 | 0.80 K1 X1 | 0.80 K1 X2 F1 | 0.00 K0 X0 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X0 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 F1 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 |
| L&A 005 | 1 | 0.80 K1 X1 | 0.80 K1 X2 | 0.00 K0 X0 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X1 | 0.80 K1 X1 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 |
| L&A 006 | clean | 0.00 K0 X0 F1 | 0.00 K0 X0 F2 | 1.00 K0 X0 | 0.00 K0 X0 F2 | 0.00 K0 X0 F1 | 1.00 K0 X0 | 0.00 K0 X0 F1 | 0.00 K0 X0 F1 | 0.00 K0 X0 F2 | 0.00 K0 X0 F1 | 0.00 K0 X0 F1 | 0.00 K0 X0 F1 | 0.00 K0 X0 F1 | 0.00 K0 X0 F1 |
| L&A 007 | 1 | 0.80 K1 X2 | 0.80 K1 X2 | 0.00 K0 X0 | 0.80 K1 X2 | 0.80 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 |
| L&A 008 | 1 | 0.80 K1 X0 | 0.80 K1 X1 | 0.00 K0 X0 | 0.80 K1 X2 | 0.80 K1 X1 | 0.80 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 | 0.80 K1 X2 | 0.80 K1 X2 | 0.50 K1 X2 | 0.50 K1 X2 |
| L&A 009 | clean | 0.00 K0 X0 | 0.00 K0 X0 | 1.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 |
| L&A 011 | 1 | 0.50 K0 X0 | 0.50 K0 X0 | 0.00 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.00 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 | 0.50 K0 X0 |
| L&A 013 | 1 | 0.50 K0 X0 | 0.80 K1 X0 | 0.00 K0 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 | 0.80 K1 X0 |
| L&A 014 | 1 | 0.80 K1 X1 | 0.80 K1 X3 | 0.00 K0 X0 | 0.80 K1 X3 | 0.80 K1 X1 | 0.80 K1 X2 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 | 0.80 K1 X3 |
| L&A 015 | 1 | 0.80 K0 X1 | 0.80 K0 X3 | 0.00 K0 X0 | 0.50 K0 X2 | 0.50 K0 X2 | 0.50 K0 X2 | 0.80 K0 X2 | 0.80 K0 X2 | 0.80 K0 X2 | 0.50 K0 X3 | 0.80 K0 X2 | 0.80 K0 X2 | 0.80 K0 X3 | 0.80 K0 X3 |
| L&A 016 | clean | 0.00 K0 X1 | 0.00 K0 X1 | 1.00 K0 X0 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X1 |
| L&A 017 | clean | 0.00 K0 X2 | 0.00 K0 X2 | 1.00 K0 X0 | 0.00 K0 X2 | 0.00 K0 X1 | 0.00 K0 X1 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 |
| L&A 018 | clean | 0.00 K0 X0 | 0.00 K0 X0 | 1.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 | 0.00 K0 X0 |
| L&A 019 | clean | 0.00 K0 X1 | 0.00 K0 X2 | 1.00 K0 X0 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 | 0.00 K0 X2 |

## Judgement calls that move the numbers

- **LA1-01** (price manipulation in getPrice): credited to findings that name the oracle's balance-derived spot
  price, which a donation or flash loan moves, feeding update()/getPrice. The separate "sum divided by 10" averaging
  error is the real extra LA1-X1, not the known bug.
- **LA15-01** (reserve ordering in buy): no finding names it. The sqrt-scaling findings point at the same buy formula
  but describe a different root cause (a scale error that makes buys revert), so they are not credited. Crediting them
  would add one known bug to every entry except cdsecurity (and remove one real extra).
- **AA5-02**: the key's scenario (first stake) does not revert, because of an early return when lastUpdateBlock is 0.
  Findings that name the same division by totalStaked = 0 for returning stakers are credited.
- **AA6-01**: a separate "executeTokenTransfer has no nonce" finding next to an executeTransfer nonce finding is a
  duplicate. The unsigned token address (AA6-X1) and the missing chain/contract binding (AA6-X2) are real extras.
- **logic-and-arithmetics case-006** (clean): collateral and debt are both ETH, so the "oracle is ignored, collateral
  valued 1:1" findings (and "loans are paid from other users' collateral") are false positives. This is most of the
  false-positive column: 12 entries have one here. False positives elsewhere: auditmos 1, scv-scan 1, trailofbits 1.
- **QA rules applied throughout**: unchecked ERC20 returns and fee-on-transfer handling (need a non-standard token),
  admin/owner powers, 2300-gas transfer, self-harm by the party that configures the object, and code paths that move
  no value or cannot be reached.
- A finding that restates other findings of the same entry in the same case counts as a duplicate (column D).
