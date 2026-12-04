# ScaBench scores (preliminary)

Benchmark: [ScaBench](https://github.com/scabench-org/scabench) at commit `eec0020` (MIT), dataset
`curated-2025-08-18`. Cases: code4rena_bakerfi-invitational_2025_02, code4rena_kinetiq_2025_07,
code4rena_lambowin_2025_02 ([cases.md](cases.md)). 71 known bugs: 14 High, 31 Medium, 26 Low. The answer keys were
hash-checked before scoring. Scored by a session that did no auditing. Matched findings with a reason each:
`<case>/matches.json`.

## Scoring method

- By meaning: a finding matches at most one known bug when it names the same root cause at the same code. The
  entry's own severity label does not matter. Each known bug is credited once per entry.
- Unmatched findings are judged as real extra bug (a High/Medium outside the key), QA (true but Low/Info, a design or
  admin choice, or not contest-awarded), false positive (FP) or duplicate (D).
- Precision (bugs only) = (known + real extra) / (known + real extra + FP). Precision (leaderboard) = (known + real
  extra + QA) / (known + real extra + QA + FP). Signal rate = (known + real extra) / scored findings, so QA and
  duplicates count against it.
- Pashov "leads" are judged but not scored. CDSecurity's readiness rows count as QA.
- For both Proof of Audits entries the scored findings are the published `findings.json` of each case.
- ScaBench's own scorer (`scoring/scorer_v2`) is not deterministic: it asks an LLM (default `gpt-4o`) to decide
  each match. This sandbox has no OpenAI key, so it was not run. Only the meaning-based scores below exist.

## Totals across the 3 cases

Recall is over all 71 known bugs. H+M recall is over the 45 Highs and Mediums.

| Entry | High (of 14) | Medium (of 31) | Low (of 26) | Known found | Recall | H+M recall | Real extra | QA | FP | D | Scored findings | Precision (bugs only) | Precision (leaderboard) | Signal rate | Exploit-proven (all / on known bugs) | Model |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Proof of Audits + all skills | 12 | 13 | 1 | 26 | 37% | 56% | 0 | 26 | 0 | 4 | 56 | 100% | 100% | 46% | 36 / 22 | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 |
| Proof of Audits | 13 | 10 | 0 | 23 | 32% | 51% | 0 | 16 | 0 | 3 | 42 | 100% | 100% | 55% | 30 / 18 | claude-opus-5.5, gpt-5.6-sol, claude-sonnet-5.5 |
| trailofbits | 10 | 12 | 1 | 23 | 32% | 49% | 0 | 16 | 0 | 0 | 39 | 100% | 100% | 59% | 0 | claude-opus-5.5 |
| darknavy-contract-auditor | 10 | 12 | 0 | 22 | 31% | 49% | 0 | 19 | 0 | 1 | 42 | 100% | 100% | 52% | 0 | claude-opus-5.5 |
| zeroskills | 11 | 11 | 0 | 22 | 31% | 49% | 0 | 11 | 0 | 0 | 33 | 100% | 100% | 67% | 0 | claude-opus-5.5 |
| quillshield | 10 | 12 | 0 | 22 | 31% | 49% | 0 | 21 | 1 | 0 | 44 | 96% | 98% | 50% | 0 | claude-opus-5.5 |
| auditmos | 9 | 11 | 1 | 21 | 30% | 44% | 0 | 17 | 1 | 0 | 39 | 95% | 97% | 54% | 0 | claude-opus-5.5 |
| gebug-audit | 9 | 10 | 0 | 19 | 27% | 42% | 0 | 7 | 0 | 0 | 26 | 100% | 100% | 73% | 0 | claude-opus-5.5 |
| ultrafuzz (reduced) | 9 | 10 | 0 | 19 | 27% | 42% | 0 | 14 | 0 | 2 | 35 | 100% | 100% | 54% | 0 | claude-opus-5.5 |
| sc-auditor | 8 | 9 | 0 | 17 | 24% | 38% | 0 | 12 | 0 | 0 | 29 | 100% | 100% | 59% | 9 / 8 | claude-opus-5.5 |
| pashov-solidity-auditor | 10 | 4 | 0 | 14 | 20% | 31% | 0 | 4 | 0 | 2 | 20 (+13 leads) | 100% | 100% | 70% | 0 | claude-opus-5.5 |
| scv-scan | 7 | 7 | 0 | 14 | 20% | 31% | 0 | 4 | 0 | 0 | 18 | 100% | 100% | 78% | 0 | claude-opus-5.5 |
| 0xsimao-ai | 6 | 4 | 1 | 11 | 15% | 22% | 0 | 15 | 0 | 1 | 27 | 100% | 100% | 41% | 0 | claude-opus-5.5 |
| cdsecurity | 0 | 0 | 0 | 0 | 0% | 0% | 0 | 122 | 0 | 0 | 122 | n/a | 100% | 0% | 0 | claude-opus-5.5 |
| GPTScan | unavailable: needs an OpenAI API key | | | | | | | | | | | | | | | |

Credits are blank: they are added from usage records.

CDSecurity checks audit readiness and is not a bug finder. All its items are readiness rows, scored QA.

Exploit-proven means a PoC that was executed and passed. For sc-auditor it is the Foundry PoCs its reports mark PASS.
No other solo skill executed a PoC.

### Score notes for the Proof of Audits entries

- Both entries: Claude fallback validator, same-family skeptic.
- Fuzzing ran at 300 runs per test instead of 2,000.
- Lambowin PoCs ran on mocks for Uniswap V3, OKX and Morpho (no mainnet fork).
- The combined entry ("Proof of Audits + all skills") takes all 12 solo findings files as input, so part of its
  known bugs come from the solo skills.
- No run time was recorded for either entry.

## Per case

H/M/L = known bugs found by key severity.

| Entry | bakerfi H/M/L (7/16/9) | bakerfi recall | kinetiq H/M/L (3/5/17) | kinetiq recall | lambowin H/M/L (4/10/0) | lambowin recall |
|---|---|---|---|---|---|---|
| Proof of Audits + all skills | 7/11/1 | 59% | 3/1/0 | 16% | 2/1/0 | 21% |
| Proof of Audits | 7/8/0 | 47% | 3/1/0 | 16% | 3/1/0 | 29% |
| trailofbits | 6/6/1 | 41% | 2/2/0 | 16% | 2/4/0 | 43% |
| darknavy-contract-auditor | 6/7/0 | 41% | 2/1/0 | 12% | 2/4/0 | 43% |
| zeroskills | 6/6/0 | 38% | 3/2/0 | 20% | 2/3/0 | 36% |
| quillshield | 6/6/0 | 38% | 2/2/0 | 16% | 2/4/0 | 43% |
| auditmos | 5/5/1 | 34% | 2/1/0 | 12% | 2/5/0 | 50% |
| gebug-audit | 6/5/0 | 34% | 1/1/0 | 8% | 2/4/0 | 43% |
| ultrafuzz (reduced) | 5/6/0 | 34% | 2/1/0 | 12% | 2/3/0 | 36% |
| sc-auditor | 3/5/0 | 25% | 3/1/0 | 16% | 2/3/0 | 36% |
| pashov-solidity-auditor | 6/3/0 | 28% | 2/0/0 | 8% | 2/1/0 | 21% |
| scv-scan | 3/5/0 | 25% | 2/0/0 | 8% | 2/2/0 | 29% |
| 0xsimao-ai | 2/2/1 | 16% | 2/1/0 | 12% | 2/1/0 | 21% |
| cdsecurity | 0/0/0 | 0% | 0/0/0 | 0% | 0/0/0 | 0% |
| GPTScan | unavailable | | unavailable | | unavailable | |

### Time per case

| Entry | bakerfi | kinetiq | lambowin |
|---|---|---|---|
| Proof of Audits | not recorded | not recorded | not recorded |
| Proof of Audits + all skills | not recorded | not recorded | not recorded |
| trailofbits | ~15 min | ~15 min | ~3 h wall, interrupted; active well under 1 h |
| darknavy-contract-auditor | ~3 h wall, mostly stalled turns | ~1-2 min | ~1 min tool time plus reasoning |
| quillshield | ~3 min | ~3 min | ~10 min (not captured exactly) |
| zeroskills | ~3 h wall incl. interruptions | ~1.5 min | ~1 min 10 s |
| auditmos | ~3 h wall incl. interruptions and setup | ~3 min | ~1 min (approximate) |
| gebug-audit | ~3 min | ~2 min | ~177 min wall (session spans more than this case) |
| ultrafuzz (reduced) | ~25 min active | ~4 min | ~4 min |
| sc-auditor | ~8 min | ~7 min | ~7 min |
| pashov-solidity-auditor | 147 s | ~15 min active (2 h 50 min wall) | ~8 min |
| scv-scan | ~2 min | ~1-2 min | ~20 min (approximate) |
| 0xsimao-ai | ~5.5 min | ~10 min active (2 h 50 min wall) | ~4 min 15 s |
| cdsecurity | 2 min tool run | 22 s tool run | 15 s tool run (about 180 min for all three cases) |

The run was interrupted by a session crash and resumed, so several wall-clock times overstate the work.

## Judgment calls that move the numbers

- bakerfi H-04 scope: with a leverage-only reading, darknavy and pashov lose H-04.
- bakerfi H-05 for trailofbits: with a griefing-only reading, only the two Proof of Audits entries find H-05.
- bakerfi M-12 for the combined entry: with a strict reading it drops to 18 on bakerfi.
- bakerfi: one Proof of Audits finding was counted as a duplicate; scored separately the own entry would have 16 on
  bakerfi and M-03 two finders.
- kinetiq H-01/M-03 share a root cause; every cancel finding was credited to H-01. Under the alternative, finders that
  name the leftover L1 withdrawal (quillshield, sc-auditor, scv-scan, trailofbits, zeroskills, both Proof of Audits
  entries) trade one High for one Medium; counts stay the same.
- kinetiq 8-decimal rewards/slashing in the exchange ratio (8 entries, PoC in both Proof of Audits entries) is scored
  QA. If a later judge counts it as real, add one real extra bug to 0xsimao-ai, gebug-audit, pashov, quillshield,
  trailofbits, zeroskills and both Proof of Audits entries.
- lambowin H-04: credited only when the finding states a caller-chosen effect on the rebalance itself; sandwich-only
  findings are contest QA-03. Under the lenient reading the combined entry also gets H-04 (4/14 on lambowin).

## Per known bug: which entries found it

PoA = Proof of Audits; PoA+ = Proof of Audits + all skills. \* = judgment call (see above).

### bakerfi-invitational

| Bug | Sev | Title | Found by |
|---|---|---|---|
| H-01 | H | StrategySupplyERC4626 returns shares instead of assets | 0xsimao, auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-02 | H | Anyone can call StrategySupplyBase.harvest | 0xsimao, auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, zeroskills, PoA, PoA+ |
| H-03 | H | _deployedAmount not updated on undeploy | auditmos, darknavy, gebug, pashov, quillshield, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-04 | H | Decimal conversions between vault and strategy | darknavy\*, gebug, pashov\*, quillshield, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-05 | H | pullTokensWithPermit front-run steals tokens | trailofbits\*, PoA, PoA+ |
| H-06 | H | Router ERC20 allowances drained | auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-07 | H | Router share allowances drained | auditmos, darknavy, gebug, pashov, quillshield, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-01 | M | VaultBase is not ERC4626 compliant | auditmos, darknavy, gebug, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-02 | M | New strategy has no allowance | auditmos, darknavy, gebug, pashov, quillshield, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-03 | M | removeStrategy cannot remove a leverage strategy | gebug |
| M-04 | M | Donation at totalSupply 0 bricks the vault | PoA, PoA+ |
| M-05 | M | Permit does not work with DAI | none |
| M-06 | M | rebalance not paused | PoA+ |
| M-07 | M | Max deposit limit bypass | 0xsimao, auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-08 | M | dispatch PULL_TOKEN compares the full action word | auditmos, darknavy, gebug, quillshield, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-09 | M | Non-whitelisted recipient can receive shares | none |
| M-10 | M | Withdrawals DoSed by undeploy(0) | darknavy, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-11 | M | Morpho assetsMax ignores accrued interest | PoA, PoA+ |
| M-12 | M | One paused third party blocks all withdrawals | PoA+\* |
| M-13 | M | Cannot remove the last strategy | auditmos, darknavy, quillshield, sc-auditor, scv-scan, ultrafuzz, zeroskills, PoA, PoA+ |
| M-14 | M | Morpho _asset can differ from loanToken | none |
| M-15 | M | Router hits the max deposit limit | none |
| M-16 | M | undeploy returns requested, not withdrawn, amount | 0xsimao, darknavy, sc-auditor, trailofbits, PoA+ |
| L-01 | L | enableRoute allowance max-1 | none |
| L-02 | L | withdrawVault lacks zero-address check | auditmos |
| L-03 | L | removeStrategy emits the wrong address | 0xsimao, trailofbits, PoA+ |
| L-04 to L-09 | L | (six Lows) | none credited |

### kinetiq

| Bug | Sev | Title | Found by |
|---|---|---|---|
| H-01 | H | cancelWithdrawal does not restore hypeBuffer | 0xsimao, darknavy, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-02 | H | Queued withdrawals escape a later slash | 0xsimao, auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-03 | H | receive() restakes HYPE returned from HyperCore | auditmos, pashov, sc-auditor, zeroskills, PoA, PoA+ |
| M-01 | M | processValidatorRedelegation checks the EVM balance | 0xsimao, auditmos, darknavy, gebug, quillshield, sc-auditor, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-02 | M | confirmWithdrawal ignores withdrawalPaused | quillshield, zeroskills |
| M-03 | M | cancelWithdrawal leaves buffer and pending L1 withdrawal | none credited\* |
| M-04 | M | Withdrawals processed before deposits | trailofbits |
| M-05 | M | Deleting a huge `_pendingDeposits` array exceeds gas | none |
| L-01 to L-17 | L | (17 Lows) | none |

### lambowin

| Bug | Sev | Title | Found by |
|---|---|---|---|
| H-01 | H | cashIn mints msg.value instead of amount | 0xsimao, auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-02 | H | createPair front-run DoSes LamboFactory | auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| H-03 | H | directionMask assumes WETH is token1 | none |
| H-04 | H | Anyone can call rebalance with arbitrary values | 0xsimao\*, PoA |
| M-01 | M | Loan cap per block consumed by cheap launches | auditmos, darknavy, gebug, pashov, quillshield, sc-auditor, trailofbits, ultrafuzz, zeroskills, PoA, PoA+ |
| M-02 | M | _getTokenInOut formula wrong for a V3 pool | auditmos, darknavy, gebug, quillshield, sc-auditor, ultrafuzz |
| M-03 | M | No deadline on buyQuote/sellQuote | auditmos, scv-scan, trailofbits |
| M-04 | M | ETH accumulates in the router | 0xsimao, auditmos, darknavy, gebug, quillshield, sc-auditor, scv-scan, trailofbits, ultrafuzz, zeroskills |
| M-05 | M | Wrong struct field / sqrtPriceLimitX96 = 0 in quoter call | none |
| M-06 | M | Malicious directionMask selects another pool | auditmos, darknavy, gebug, quillshield, trailofbits, zeroskills |
| M-07 | M | profit > 0 requirement blocks peg upkeep | none |
| M-08 | M | Front-run makes rebalance revert | none |
| M-09 | M | OKX commission can DoS rebalance | none |
| M-10 | M | VirtualToken hardcodes 18 decimals | none |

## Proof of Audits versus the solo skills

Union of the 12 solo skills: bakerfi 17/32, kinetiq 6/25 (H-01, H-02, H-03, M-01, M-02, M-04; no Lows), lambowin 8/14.

Found by Proof of Audits and by no solo skill:
- bakerfi M-04 (donation at totalSupply 0) and M-11 (Morpho assetsMax ignores interest): both entries.
- bakerfi M-06 (rebalance not paused) and M-12\* (one failing strategy blocks all withdrawals): combined entry only.
- kinetiq and lambowin: nothing. On lambowin, H-04 was found otherwise only by 0xsimao-ai under the lenient reading.

Found by solo skills and by neither Proof of Audits entry:
- bakerfi M-03 (gebug) and L-02 (auditmos). The own entry also misses M-16 and L-03, which the combined entry
  recovered.
- kinetiq M-02 (quillshield, zeroskills) and M-04 (trailofbits).
- lambowin M-02, M-03, M-04 and M-06 (found by 3 to 10 solo skills each).

The combined entry had every solo finding as input and still did not report bakerfi M-03 and L-02, kinetiq M-02 and
M-04, or lambowin M-02, M-03, M-04 and M-06. On lambowin it scores below the own entry (3 vs 4) because its rebalance
finding states only the sandwich harm.

Found by no entry: bakerfi M-05, M-09, M-14, M-15, L-01, L-04 to L-09; kinetiq M-03 (as credited), M-05, all 17 Lows;
lambowin H-03, M-05, M-07, M-08, M-09, M-10.
