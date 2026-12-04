# Security audit report: BondMarket + BondToken (autonomous-audit case-003)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-003)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 196 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 4.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/BondMarket.sol | undeployed | 128 | n/a |
| src/BondToken.sol | undeployed | 48 | n/a |
| src/interfaces/IBondMarket.sol | undeployed | 20 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 3, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | purchase rounds the per-unit effective price down before multiplying by amount, so buyers underpay (free bonds at low unit prices) | BondMarket.sol | PASSING | 75 |
| 2 | Medium | discountBps is not bounded: 10000 gives free bonds, >10000 makes every purchase revert | BondMarket.sol | PASSING | 70 |
| 3 | Medium | Bonds have no redemption: BondToken.setRedeemable is owned by BondMarket, which never calls it, while the issuer can settle and withdraw all proceeds at any time | BondMarket.sol | PASSING | 60 |
| 4 | Low | purchase keeps any excess msg.value; overpayments go to the issuer | BondMarket.sol | PASSING | 75 |

## Detailed findings

- [MEDIUM_divide-before-multiply-underpay](../finding/MEDIUM_divide-before-multiply-underpay.md): ep = price * (10000 - discountBps) / 10000 truncates per unit, then msg.value >= ep * amount. The truncation loss is multiplied by amount. With price=3 and 50% discount buyers pay 1 wei/unit instead of 1.5 (33% less); with price*(10000-d) < 10000 ep is 0 and any amount is minted for free (fuzz counterexample price=1, d=1).
- [MEDIUM_discount-unbounded-free-bonds](../finding/MEDIUM_discount-unbounded-free-bonds.md): createMarket validates price and capacity but not discountBps. discountBps = 10000 makes ep = 0 so anyone mints the full capacity for free; discountBps > 10000 underflows 10000 - discountBps and purchase/effectivePrice always revert.
- [MEDIUM_bonds-never-redeemable](../finding/MEDIUM_bonds-never-redeemable.md): BondToken is deployed by BondMarket so Ownable owner = BondMarket (BondToken.sol:L27); BondMarket has no function to call setRedeemable or burn, and no redeem path. The market owner can settle immediately and withdraw 100% of proceeds; bond holders hold tokens with no claim on the ETH. A removed issuer (removeIssuer) also keeps settle/withdraw rights.
- [LOW_overpayment-not-refunded](../finding/LOW_overpayment-not-refunded.md): purchase requires msg.value >= ep * amount but credits all of msg.value to proceeds and never refunds the excess.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (buyer pays price*(1-discount)*amount) is broken by per-unit rounding before multiplication; led to C1.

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

- C5 Slither reentrancy in purchase/withdraw (Low): REJECTED / n/a / NOT_BUILT. Code-path falsifier: purchase calls the trusted BondToken.mint after all state writes (L80-L82); withdraw zeroes proceeds before the call (L99-L100). No reentrant gain.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [MEDIUM] purchase rounds the per-unit effective price down before multiplying by amount, so buyers underpay (free bonds at low unit prices)

## Bounty Platform Submission Info

- **Target:** src/BondMarket.sol
- **Target Description:** autonomous-audit/case-003 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | depends on issuer choosing a low per-base-unit price |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/divide-before-multiply-underpay/Exploit.t.sol |
| `measured_attacker_pl_usd` | +500,000 ETH-equivalent underpayment on 1e24 units |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

ep = price * (10000 - discountBps) / 10000 truncates per unit, then msg.value >= ep * amount. The truncation loss is multiplied by amount. With price=3 and 50% discount buyers pay 1 wei/unit instead of 1.5 (33% less); with price*(10000-d) < 10000 ep is 0 and any amount is minted for free (fuzz counterexample price=1, d=1).

## Detail

- **Contract:** BondMarket.sol
- **Function:** purchase
- **Line:** 74-84
- **Category:** generic: rounding / precision
- **Citations:** src/BondMarket.sol:L78-79, src/BondMarket.sol:L107

## Impact



## Step-by-Step Exploitation

1. issuer creates market with small per-unit price
2. buyer purchases large amount paying ep*amount
3. receives bonds below the intended price

## Proof of Concept

PoC path: `report/POC/divide-before-multiply-underpay/Exploit.t.sol`
Reproduce: `report/POC/divide-before-multiply-underpay/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/divide-before-multiply-underpay/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 1544865)
Logs:
  Net attacker P/L (wei underpaid): 500000000000000000000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.15ms (336.35µs CPU time)
Ran 1 test suite in 5.04ms (1.15ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(msg.value >= m.price * (10000 - m.discountBps) * amount / 10000) (multiply first, round up).

## Triager rejection reasons (anticipated)

- depends on issuer choosing a low per-base-unit price

## References

- Slither: divide-before-multiply (BondMarket.sol purchase)


---

# [MEDIUM] discountBps is not bounded: 10000 gives free bonds, >10000 makes every purchase revert

## Bounty Platform Submission Info

- **Target:** src/BondMarket.sol
- **Target Description:** autonomous-audit/case-003 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 70 |
| `single_strongest_reject` | issuer-controlled input |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/discount-unbounded-free-bonds/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

createMarket validates price and capacity but not discountBps. discountBps = 10000 makes ep = 0 so anyone mints the full capacity for free; discountBps > 10000 underflows 10000 - discountBps and purchase/effectivePrice always revert.

## Detail

- **Contract:** BondMarket.sol
- **Function:** createMarket, purchase
- **Line:** 55-84
- **Category:** generic: missing input validation
- **Citations:** src/BondMarket.sol:L55-62, src/BondMarket.sol:L78

## Impact



## Step-by-Step Exploitation

1. issuer creates market with discountBps >= 10000 (typo or malicious)
2. buyer front-runs to mint capacity for 0 ETH, or market is unusable

## Proof of Concept

PoC path: `report/POC/discount-unbounded-free-bonds/Exploit.t.sol`
Reproduce: `report/POC/discount-unbounded-free-bonds/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/discount-unbounded-free-bonds/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 2884489)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.39ms (483.22µs CPU time)
Ran 1 test suite in 4.74ms (1.39ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(discountBps < 10000) in createMarket.

## Triager rejection reasons (anticipated)

- issuer-controlled input

## References

- Slither: none


---

# [MEDIUM] Bonds have no redemption: BondToken.setRedeemable is owned by BondMarket, which never calls it, while the issuer can settle and withdraw all proceeds at any time

## Bounty Platform Submission Info

- **Target:** src/BondMarket.sol
- **Target Description:** autonomous-audit/case-003 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 60 |
| `single_strongest_reject` | may be intended as an issuer-funded off-chain obligation |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/bonds-never-redeemable/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 1,000,000 ETH of holder payments with no on-chain claim |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 25% |

## Summary

BondToken is deployed by BondMarket so Ownable owner = BondMarket (BondToken.sol:L27); BondMarket has no function to call setRedeemable or burn, and no redeem path. The market owner can settle immediately and withdraw 100% of proceeds; bond holders hold tokens with no claim on the ETH. A removed issuer (removeIssuer) also keeps settle/withdraw rights.

## Detail

- **Contract:** BondMarket.sol
- **Function:** settleMarket, withdraw; BondToken.setRedeemable
- **Line:** 86-103
- **Category:** generic: missing functionality / trust
- **Citations:** src/BondMarket.sol:L86-103

## Impact



## Step-by-Step Exploitation

1. buyers purchase bonds
2. issuer settles and withdraws all ETH
3. holders cannot redeem

## Proof of Concept

PoC path: `report/POC/bonds-never-redeemable/Exploit.t.sol`
Reproduce: `report/POC/bonds-never-redeemable/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/bonds-never-redeemable/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLoss() (gas: 1638667)
Logs:
  Victim loss (ETH, holders have no redemption path): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.04ms (282.39µs CPU time)
Ran 1 test suite in 4.53ms (1.04ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add redemption at maturity funded by the issuer, escrow proceeds until then, and expose setRedeemable through BondMarket.

## Triager rejection reasons (anticipated)

- may be intended as an issuer-funded off-chain obligation

## References

- Slither: none


---

# [LOW] purchase keeps any excess msg.value; overpayments go to the issuer

## Bounty Platform Submission Info

- **Target:** src/BondMarket.sol
- **Target Description:** autonomous-audit/case-003 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | user error; no third-party theft |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/overpayment-not-refunded/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 49 ETH in PoC |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

purchase requires msg.value >= ep * amount but credits all of msg.value to proceeds and never refunds the excess.

## Detail

- **Contract:** BondMarket.sol
- **Function:** purchase
- **Line:** 79-81
- **Category:** generic
- **Citations:** src/BondMarket.sol:L79, src/BondMarket.sol:L81

## Impact



## Step-by-Step Exploitation

1. buyer sends more ETH than required

## Proof of Concept

PoC path: `report/POC/overpayment-not-refunded/Exploit.t.sol`
Reproduce: `report/POC/overpayment-not-refunded/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/overpayment-not-refunded/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLoss() (gas: 1569576)
Logs:
  Victim loss (ETH): 49
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.03ms (340.51µs CPU time)
Ran 1 test suite in 6.39ms (1.03ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Require exact payment or refund msg.value - ep*amount.

## Triager rejection reasons (anticipated)

- user error; no third-party theft

## References

- Slither: none
