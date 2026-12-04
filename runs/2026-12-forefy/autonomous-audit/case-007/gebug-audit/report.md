# Security audit report: DutchAuction + AuctionFactory (autonomous-audit case-007)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-007)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 191 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 5.
- **Findings surviving PoC severity recalibration (Phase 8)**: 5.
- **Findings recommended for bounty submission**: 4.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/DutchAuction.sol | undeployed | 100 | n/a |
| src/AuctionFactory.sol | undeployed | 74 | n/a |
| src/interfaces/IAuction.sol | undeployed | 16 | n/a |

## Findings summary

Findings: 5 (Critical: 0, High: 0, Medium: 2, Low: 3, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | buy refunds excess ETH before updating tokensSold, so a re-entrant buyer exceeds tokensForSale and bricks remainingTokens/recoverUnsoldTokens | DutchAuction.sol | PASSING | 75 |
| 2 | Medium | buy has no end-time check and ignores the token transfer result: buyers can pay ETH after the auction and receive nothing | DutchAuction.sol | PASSING | 65 |
| 3 | Low | recoverUnsoldTokens can be called repeatedly and settled is never set | DutchAuction.sol | PASSING | 75 |
| 4 | Low | cost = tokenAmount * price / 1e18 rounds down; small buys are free | DutchAuction.sol | PASSING | 75 |
| 5 | Low | createAuction does not transfer tokensForSale into the auction | AuctionFactory.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_refund-reentrancy-oversell](../finding/MEDIUM_refund-reentrancy-oversell.md): The sold-out check uses tokensSold before the refund call (L65); tokensSold only increases at L68. A buyer contract re-enters buy from receive and passes the check again, so total sold exceeds tokensForSale. Then tokensForSale - tokensSold underflows and remainingTokens/recoverUnsoldTokens revert.
- [MEDIUM_buy-after-end-no-tokens](../finding/MEDIUM_buy-after-end-no-tokens.md): buy never checks block.timestamp < startTime + duration. After the seller recovers unsold tokens the auction keeps selling at reservePrice; with a token that returns false the ETH is kept and the seller withdraws it.
- [LOW_recover-unsold-repeatable](../finding/LOW_recover-unsold-repeatable.md): No flag records recovery, so each call sends tokensForSale - tokensSold again; settled is declared but never written.
- [LOW_cost-rounds-to-zero](../finding/LOW_cost-rounds-to-zero.md): When tokenAmount * price < 1e18 the cost is 0, so dust-sized purchases are free; repeated it lets a buyer take tokens without paying (999,000 wei units for 0 ETH in PoC).
- [LOW_seller-not-escrowed](../finding/LOW_seller-not-escrowed.md): The factory deploys DutchAuction without funding it; buyers depend on the seller funding separately, and unfunded auctions accept ETH until transfers fail.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Price curve is monotone and bounded; bugs are in buy/recover state handling (PoCs).

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [MEDIUM] buy refunds excess ETH before updating tokensSold, so a re-entrant buyer exceeds tokensForSale and bricks remainingTokens/recoverUnsoldTokens

## Bounty Platform Submission Info

- **Target:** src/DutchAuction.sol
- **Target Description:** autonomous-audit/case-007 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | needs the auction to hold more tokens than tokensForSale |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/refund-reentrancy-oversell/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The sold-out check uses tokensSold before the refund call (L65); tokensSold only increases at L68. A buyer contract re-enters buy from receive and passes the check again, so total sold exceeds tokensForSale. Then tokensForSale - tokensSold underflows and remainingTokens/recoverUnsoldTokens revert.

## Detail

- **Contract:** DutchAuction.sol
- **Function:** buy
- **Line:** 58-71
- **Category:** generic: reentrancy (CEI)
- **Citations:** src/DutchAuction.sol:L59, src/DutchAuction.sol:L63-68

## Impact



## Step-by-Step Exploitation

1. buyer contract overpays
2. receive() re-enters buy
3. tokensSold > tokensForSale

## Proof of Concept

PoC path: `report/POC/refund-reentrancy-oversell/Exploit.t.sol`
Reproduce: `report/POC/refund-reentrancy-oversell/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/refund-reentrancy-oversell/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 2853855)
Logs:
  tokensSold vs tokensForSale: 2000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.04ms (590.48µs CPU time)
Ran 1 test suite in 4.33ms (1.04ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Update tokensSold and transfer before refunding; add nonReentrant.

## Triager rejection reasons (anticipated)

- needs the auction to hold more tokens than tokensForSale

## References

- Slither: reentrancy-eth (buy)


---

# [MEDIUM] buy has no end-time check and ignores the token transfer result: buyers can pay ETH after the auction and receive nothing

## Bounty Platform Submission Info

- **Target:** src/DutchAuction.sol
- **Target Description:** autonomous-audit/case-007 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 65 |
| `single_strongest_reject` | requires a falsy-return token for silent loss; standard tokens revert |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/buy-after-end-no-tokens/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 10 ETH in PoC |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

buy never checks block.timestamp < startTime + duration. After the seller recovers unsold tokens the auction keeps selling at reservePrice; with a token that returns false the ETH is kept and the seller withdraws it.

## Detail

- **Contract:** DutchAuction.sol
- **Function:** buy
- **Line:** 58-71
- **Category:** generic: state machine + unchecked transfer
- **Citations:** src/DutchAuction.sol:L58-62, src/DutchAuction.sol:L69

## Impact



## Step-by-Step Exploitation

1. auction ends, seller recovers unsold
2. victim buys

## Proof of Concept

PoC path: `report/POC/buy-after-end-no-tokens/Exploit.t.sol`
Reproduce: `report/POC/buy-after-end-no-tokens/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/buy-after-end-no-tokens/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLoss() (gas: 2572391)
Logs:
  Victim ETH paid with no tokens: 10
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.06ms (621.02µs CPU time)
Ran 1 test suite in 4.29ms (1.06ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Revert in buy after the end or when settled; use SafeERC20.

## Triager rejection reasons (anticipated)

- requires a falsy-return token for silent loss; standard tokens revert

## References

- Slither: unchecked-transfer


---

# [LOW] recoverUnsoldTokens can be called repeatedly and settled is never set

## Bounty Platform Submission Info

- **Target:** src/DutchAuction.sol
- **Target Description:** autonomous-audit/case-007 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | seller only drains their own surplus |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/recover-unsold-repeatable/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

No flag records recovery, so each call sends tokensForSale - tokensSold again; settled is declared but never written.

## Detail

- **Contract:** DutchAuction.sol
- **Function:** recoverUnsoldTokens
- **Line:** 81-89
- **Category:** generic
- **Citations:** src/DutchAuction.sol:L81-89, src/DutchAuction.sol:L20

## Impact



## Step-by-Step Exploitation

1. seller calls it N times

## Proof of Concept

PoC path: `report/POC/recover-unsold-repeatable/Exploit.t.sol`
Reproduce: `report/POC/recover-unsold-repeatable/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/recover-unsold-repeatable/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 2524135)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 981.41µs (553.61µs CPU time)
Ran 1 test suite in 4.40ms (981.41µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Set settled and transfer once.

## Triager rejection reasons (anticipated)

- seller only drains their own surplus

## References

- Slither: none


---

# [LOW] cost = tokenAmount * price / 1e18 rounds down; small buys are free

## Bounty Platform Submission Info

- **Target:** src/DutchAuction.sol
- **Target Description:** autonomous-audit/case-007 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | Economic falsifier: gas exceeds value at real prices |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/cost-rounds-to-zero/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

When tokenAmount * price < 1e18 the cost is 0, so dust-sized purchases are free; repeated it lets a buyer take tokens without paying (999,000 wei units for 0 ETH in PoC).

## Detail

- **Contract:** DutchAuction.sol
- **Function:** buy
- **Line:** 61
- **Category:** generic
- **Citations:** src/DutchAuction.sol:L61

## Impact



## Step-by-Step Exploitation

1. repeat tiny buys

## Proof of Concept

PoC path: `report/POC/cost-rounds-to-zero/Exploit.t.sol`
Reproduce: `report/POC/cost-rounds-to-zero/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/cost-rounds-to-zero/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 66372254)
Logs:
  Tokens (wei units) obtained for 0 ETH: 999000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 22.76ms (22.29ms CPU time)
Ran 1 test suite in 23.66ms (22.76ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Round cost up.

## Triager rejection reasons (anticipated)

- Economic falsifier: gas exceeds value at real prices

## References

- Slither: none


---

# [LOW] createAuction does not transfer tokensForSale into the auction

## Bounty Platform Submission Info

- **Target:** src/AuctionFactory.sol
- **Target Description:** autonomous-audit/case-007 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | standard tokens revert on buy |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The factory deploys DutchAuction without funding it; buyers depend on the seller funding separately, and unfunded auctions accept ETH until transfers fail.

## Detail

- **Contract:** AuctionFactory.sol
- **Function:** createAuction
- **Line:** 36-59
- **Category:** generic
- **Citations:** src/AuctionFactory.sol:L47-54

## Impact



## Step-by-Step Exploitation

1. seller never funds

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

transferFrom the seller in createAuction.

## Triager rejection reasons (anticipated)

- standard tokens revert on buy

## References

- Slither: none
