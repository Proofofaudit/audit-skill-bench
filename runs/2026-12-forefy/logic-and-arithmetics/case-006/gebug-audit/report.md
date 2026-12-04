# Security audit report: StableLending + CollateralOracle (logic-and-arithmetics case-006)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-006)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 169 total lines.
- **Raw findings produced by vuln-hunter**: 3.
- **Findings surviving skeptical-triager (Phase 6.5)**: 3.
- **Findings surviving PoC severity recalibration (Phase 8)**: 3.
- **Findings recommended for bounty submission**: 0.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/StableLending.sol | undeployed | 112 | n/a |
| src/CollateralOracle.sol | undeployed | 45 | n/a |
| src/interfaces/IStableLending.sol | undeployed | 12 | n/a |

## Findings summary

Findings: 3 (Critical: 0, High: 0, Medium: 1, Low: 1, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | StableLending never reads CollateralOracle: collateral is valued 1:1 with debt, so price drops never make positions liquidatable | StableLending.sol | PASSING | 55 |
| 2 | Low | liquidate gives the liquidator 100% of collateral and erases the debt with no repayment | StableLending.sol | NOT_BUILT | 75 |
| 3 | Info | CollateralOracle.transferOwnership accepts address(0) | CollateralOracle.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_oracle-ignored-no-price-risk](../finding/MEDIUM_oracle-ignored-no-price-risk.md): All LTV checks use collateral * 100 / COLLATERAL_FACTOR in raw wei with no price. CollateralOracle (price, staleness check) exists but is not referenced. If collateral and borrowed value diverge, the protocol cannot liquidate bad debt; since debt never accrues and price is never read, liquidate is unreachable.
- [LOW_liquidation-seizes-all-without-repayment](../finding/LOW_liquidation-seizes-all-without-repayment.md): No repayment is pulled and seizure is not proportional to debt. Currently unreachable (see C1), but any fix that adds price-based LTV makes it a free-seizure path.
- [INFO_oracle-ownership-zero](../finding/INFO_oracle-ownership-zero.md): Owner can be set to zero, freezing price updates; getPrice then reverts after 1 hour.

## Fuzzing summary

See `fuzzing/FUZZING.md`. LTV holds in raw units; no price is involved.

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

# [MEDIUM] StableLending never reads CollateralOracle: collateral is valued 1:1 with debt, so price drops never make positions liquidatable

## Bounty Platform Submission Info

- **Target:** src/StableLending.sol
- **Target Description:** logic-and-arithmetics/case-006 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 55 |
| `single_strongest_reject` | if collateral and loan are both ETH, 1:1 is correct and the oracle is dead code |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/oracle-ignored-no-price-risk/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | no |
| `triager_reject_probability` | 40% |

## Summary

All LTV checks use collateral * 100 / COLLATERAL_FACTOR in raw wei with no price. CollateralOracle (price, staleness check) exists but is not referenced. If collateral and borrowed value diverge, the protocol cannot liquidate bad debt; since debt never accrues and price is never read, liquidate is unreachable.

## Detail

- **Contract:** StableLending.sol
- **Function:** borrow, withdrawCollateral, liquidate, healthFactor
- **Line:** 54-98
- **Category:** lending.md: oracle integration
- **Citations:** src/StableLending.sol:L55, src/StableLending.sol:L74, src/StableLending.sol:L83, src/StableLending.sol:L97

## Impact



## Step-by-Step Exploitation

1. user borrows at 150% LTV
2. oracle price falls 90%
3. liquidate reverts NotLiquidatable

## Proof of Concept

PoC path: `report/POC/oracle-ignored-no-price-risk/Exploit.t.sol`
Reproduce: `report/POC/oracle-ignored-no-price-risk/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/oracle-ignored-no-price-risk/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 266050)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.07ms (322.51µs CPU time)
Ran 1 test suite in 4.86ms (1.07ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Value collateral with CollateralOracle.getPrice() in every LTV check.

## Triager rejection reasons (anticipated)

- if collateral and loan are both ETH, 1:1 is correct and the oracle is dead code

## References

- Slither: none


---

# [LOW] liquidate gives the liquidator 100% of collateral and erases the debt with no repayment

## Bounty Platform Submission Info

- **Target:** src/StableLending.sol
- **Target Description:** logic-and-arithmetics/case-006 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | unreachable today |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

No repayment is pulled and seizure is not proportional to debt. Currently unreachable (see C1), but any fix that adds price-based LTV makes it a free-seizure path.

## Detail

- **Contract:** StableLending.sol
- **Function:** liquidate
- **Line:** 82-93
- **Category:** generic
- **Citations:** src/StableLending.sol:L85-90

## Impact



## Step-by-Step Exploitation

1. position becomes liquidatable

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Require repayment of debt and seize debt value plus a bonus.

## Triager rejection reasons (anticipated)

- unreachable today

## References

- Slither: none


---

# [INFO] CollateralOracle.transferOwnership accepts address(0)

## Bounty Platform Submission Info

- **Target:** src/CollateralOracle.sol
- **Target Description:** logic-and-arithmetics/case-006 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | trusted owner |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Owner can be set to zero, freezing price updates; getPrice then reverts after 1 hour.

## Detail

- **Contract:** CollateralOracle.sol
- **Function:** transferOwnership
- **Line:** 41-44
- **Category:** generic
- **Citations:** src/CollateralOracle.sol:L41-44

## Impact



## Step-by-Step Exploitation

1. owner error

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix



## Triager rejection reasons (anticipated)

- trusted owner

## References

- Slither: none
