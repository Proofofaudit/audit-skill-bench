# Security audit report: BondingCurve + CurveConfig (logic-and-arithmetics case-015)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-015)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 183 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: +1,000,000 reserve tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/BondingCurve.sol | undeployed | 119 | n/a |
| src/CurveConfig.sol | undeployed | 54 | n/a |
| src/interfaces/IBondingCurve.sol | undeployed | 10 | n/a |

## Findings summary

Findings: 4 (Critical: 1, High: 1, Medium: 1, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | BondingCurve keeps only totalSupply: sell never checks or burns the caller's tokens, so anyone sells the whole supply and takes the reserve | BondingCurve.sol | PASSING | 97 |
| 2 | High | buy computes sqrt(ratio * 1e6) - 1e6, but sqrt of a 1e6-scaled ratio is ~1e3-scaled: every buy after the first underflows unless it grows the reserve 1e6x | BondingCurve.sol | PASSING | 85 |
| 3 | Medium | buy ignores the transferFrom return value, so falsy tokens mint supply without payment | BondingCurve.sol | NOT_BUILT | 60 |
| 4 | Low | CurveConfig limits are never enforced by BondingCurve and checkAndRecordTrade is callable by anyone for any trader | CurveConfig.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_sell-without-token-balance](../finding/CRITICAL_sell-without-token-balance.md): buy increments totalSupply but credits no balance to the buyer (no ERC20, no mapping). sell(tokenAmount) only checks tokenAmount <= totalSupply and pays reserveBalance * tokenAmount / totalSupply to msg.sender. Any address sells totalSupply and receives the entire reserve.
- [HIGH_sqrt-scale-buy-revert](../finding/HIGH_sqrt-scale-buy-revert.md): For a 50% reserve ratio, tokensOut = supply * (sqrt(newR/oldR) - 1). The code takes _sqrt(newR * SCALE / oldR), which is sqrt(ratio) * 1e3, then subtracts SCALE = 1e6. The difference is negative for any ratio below 1e6, so normal buys revert with underflow and the curve is unusable after the first purchase (only sell works). spotBuyPrice has the same error.
- [MEDIUM_unchecked-buy-transferfrom](../finding/MEDIUM_unchecked-buy-transferfrom.md): reserve.transferFrom result is not checked (sell and collectFees do check transfer). With a reserve token that returns false, reserveBalance and totalSupply grow without tokens arriving; later sellers drain real reserve.
- [LOW_curve-config-unused-and-open](../finding/LOW_curve-config-unused-and-open.md): BondingCurve does not call CurveConfig, so max buy/sell and cooldown protect nothing; if wired, anyone could call checkAndRecordTrade(victim, 0, 0) to put a victim on cooldown.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Round-trip harness first hit the C2 underflow; with reverting buys skipped no round-trip profit was found.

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

# [CRITICAL] BondingCurve keeps only totalSupply: sell never checks or burns the caller's tokens, so anyone sells the whole supply and takes the reserve

## Bounty Platform Submission Info

- **Target:** src/BondingCurve.sol
- **Target Description:** logic-and-arithmetics/case-015 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 97 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/sell-without-token-balance/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 reserve tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

buy increments totalSupply but credits no balance to the buyer (no ERC20, no mapping). sell(tokenAmount) only checks tokenAmount <= totalSupply and pays reserveBalance * tokenAmount / totalSupply to msg.sender. Any address sells totalSupply and receives the entire reserve.

## Detail

- **Contract:** BondingCurve.sol
- **Function:** sell, buy
- **Line:** 53-79
- **Category:** generic: missing balance accounting
- **Citations:** src/BondingCurve.sol:L64, src/BondingCurve.sol:L69-77

## Impact



## Step-by-Step Exploitation

1. victim buys with 1,000,000 reserve
2. attacker sell(totalSupply)

## Proof of Concept

PoC path: `report/POC/sell-without-token-balance/Exploit.t.sol`
Reproduce: `report/POC/sell-without-token-balance/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/sell-without-token-balance/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 223139)
Logs:
  Net attacker P/L (reserve): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.35ms (219.14µs CPU time)
Ran 1 test suite in 5.32ms (1.35ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Track balances (mint on buy, burn on sell) and require balance >= tokenAmount.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] buy computes sqrt(ratio * 1e6) - 1e6, but sqrt of a 1e6-scaled ratio is ~1e3-scaled: every buy after the first underflows unless it grows the reserve 1e6x

## Bounty Platform Submission Info

- **Target:** src/BondingCurve.sol
- **Target Description:** logic-and-arithmetics/case-015 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | DoS rather than theft |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/sqrt-scale-buy-revert/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

For a 50% reserve ratio, tokensOut = supply * (sqrt(newR/oldR) - 1). The code takes _sqrt(newR * SCALE / oldR), which is sqrt(ratio) * 1e3, then subtracts SCALE = 1e6. The difference is negative for any ratio below 1e6, so normal buys revert with underflow and the curve is unusable after the first purchase (only sell works). spotBuyPrice has the same error.

## Detail

- **Contract:** BondingCurve.sol
- **Function:** buy, spotBuyPrice
- **Line:** 53-66
- **Category:** generic: fixed-point scaling
- **Citations:** src/BondingCurve.sol:L59-61, src/BondingCurve.sol:L89

## Impact



## Step-by-Step Exploitation

1. first buy succeeds
2. any normal second buy reverts
3. only reserve-multiplying buys pass

## Proof of Concept

PoC path: `report/POC/sqrt-scale-buy-revert/Exploit.t.sol`
Reproduce: `report/POC/sqrt-scale-buy-revert/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/sqrt-scale-buy-revert/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 387516)
Logs:
  tokens out for 1e36 reserve: 999000000000000000000000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.48ms (328.94µs CPU time)
Ran 1 test suite in 5.04ms (1.48ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use _sqrt(ratio * SCALE * SCALE) / ... so the result is 1e6-scaled, e.g. _sqrt(newR * SCALE**2 / oldR) - SCALE.

## Triager rejection reasons (anticipated)

- DoS rather than theft

## References

- Slither: none


---

# [MEDIUM] buy ignores the transferFrom return value, so falsy tokens mint supply without payment

## Bounty Platform Submission Info

- **Target:** src/BondingCurve.sol
- **Target Description:** logic-and-arithmetics/case-015 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 60 |
| `single_strongest_reject` | depends on the reserve token |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | no PoC (code-walk observation) |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | no |
| `triager_reject_probability` | 20% |

## Summary

reserve.transferFrom result is not checked (sell and collectFees do check transfer). With a reserve token that returns false, reserveBalance and totalSupply grow without tokens arriving; later sellers drain real reserve.

## Detail

- **Contract:** BondingCurve.sol
- **Function:** buy
- **Line:** 54-55
- **Category:** generic: unchecked transfer
- **Citations:** src/BondingCurve.sol:L54-55

## Impact



## Step-by-Step Exploitation

1. reserve token returns false on failure

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Check the return value or use SafeERC20.

## Triager rejection reasons (anticipated)

- depends on the reserve token

## References

- Slither: unchecked-transfer


---

# [LOW] CurveConfig limits are never enforced by BondingCurve and checkAndRecordTrade is callable by anyone for any trader

## Bounty Platform Submission Info

- **Target:** src/CurveConfig.sol
- **Target Description:** logic-and-arithmetics/case-015 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | unused today |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

BondingCurve does not call CurveConfig, so max buy/sell and cooldown protect nothing; if wired, anyone could call checkAndRecordTrade(victim, 0, 0) to put a victim on cooldown.

## Detail

- **Contract:** CurveConfig.sol
- **Function:** checkAndRecordTrade
- **Line:** 33-41
- **Category:** generic
- **Citations:** src/CurveConfig.sol:L33-39

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Restrict to the curve and call it from buy/sell.

## Triager rejection reasons (anticipated)

- unused today

## References

- Slither: none
