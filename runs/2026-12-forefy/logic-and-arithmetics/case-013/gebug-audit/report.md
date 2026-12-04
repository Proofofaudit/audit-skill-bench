# Security audit report: CapitalPool + LoanReceiver (logic-and-arithmetics case-013)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-013)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 180 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 1.
- **Headline exploit attacker P/L**: +997,000 tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/CapitalPool.sol | undeployed | 116 | n/a |
| src/LoanReceiver.sol | undeployed | 52 | n/a |
| src/interfaces/IFlashLoan.sol | undeployed | 12 | n/a |

## Findings summary

Findings: 4 (Critical: 1, High: 0, Medium: 1, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | flashLoan repayment check requires only balanceBefore - amount + fee, so borrowers keep the principal and repay just the fee | CapitalPool.sol | PASSING | 97 |
| 2 | Medium | Depositors get no shares and cannot withdraw; only the owner can withdraw the whole pool to itself | CapitalPool.sol | PASSING | 60 |
| 3 | Low | LoanReceiver.onFlashLoan checks only msg.sender == pool, so anyone can make the receiver pay fees (not reachable with CapitalPool) | LoanReceiver.sol | NOT_BUILT | 75 |
| 4 | Low | flashLoan ignores the return value of token.transfer to the borrower and LoanReceiver ignores its repayment transfer result | CapitalPool.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_repayment-check-subtracts-amount](../finding/CRITICAL_repayment-check-subtracts-amount.md): The post-callback check is balanceOf >= balanceBefore - amount + fee. The correct bound is balanceBefore + fee. A borrower contract repays only the fee in onFlashLoan and keeps the full loan, draining the pool in one call (up to maxLoanAmount).
- [MEDIUM_deposits-owned-by-owner](../finding/MEDIUM_deposits-owned-by-owner.md): deposit records nothing per depositor, and withdraw is onlyOwner and pays owner. Fees are not distributed. Third-party deposits are a donation to the owner.
- [LOW_receiver-callback-unauthenticated-initiator](../finding/LOW_receiver-callback-unauthenticated-initiator.md): onFlashLoan does not check who initiated the loan. With this pool the callback always goes to msg.sender, so a third party cannot target the receiver; with a standard ERC-3156 lender (receiver parameter) anyone could drain the receiver's balance as fees.
- [LOW_unchecked-loan-transfer](../finding/LOW_unchecked-loan-transfer.md): With a falsy token the loan transfer may silently fail while stats record the loan.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (balance after loan >= before + fee) breaks for any loan.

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

# [CRITICAL] flashLoan repayment check requires only balanceBefore - amount + fee, so borrowers keep the principal and repay just the fee

## Bounty Platform Submission Info

- **Target:** src/CapitalPool.sol
- **Target Description:** logic-and-arithmetics/case-013 benchmark source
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
| `poc_path` | report/POC/repayment-check-subtracts-amount/Exploit.t.sol |
| `measured_attacker_pl_usd` | +997,000 tokens |
| `measured_victim_loss_usd` | 997,000 tokens of deposits |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The post-callback check is balanceOf >= balanceBefore - amount + fee. The correct bound is balanceBefore + fee. A borrower contract repays only the fee in onFlashLoan and keeps the full loan, draining the pool in one call (up to maxLoanAmount).

## Detail

- **Contract:** CapitalPool.sol
- **Function:** flashLoan
- **Line:** 77-95
- **Category:** generic: flash-loan repayment math
- **Citations:** src/CapitalPool.sol:L80, src/CapitalPool.sol:L84-89

## Impact



## Step-by-Step Exploitation

1. attacker contract calls flashLoan(poolBalance)
2. onFlashLoan returns only the fee
3. check passes; attacker keeps the principal

## Proof of Concept

PoC path: `report/POC/repayment-check-subtracts-amount/Exploit.t.sol`
Reproduce: `report/POC/repayment-check-subtracts-amount/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/repayment-check-subtracts-amount/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 581758)
Logs:
  Net attacker P/L (tokens): 997000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.08ms (264.88µs CPU time)
Ran 1 test suite in 6.13ms (1.08ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(balanceOf(this) >= balanceBefore + fee).

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [MEDIUM] Depositors get no shares and cannot withdraw; only the owner can withdraw the whole pool to itself

## Bounty Platform Submission Info

- **Target:** src/CapitalPool.sol
- **Target Description:** logic-and-arithmetics/case-013 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 60 |
| `single_strongest_reject` | may be a single-owner liquidity pool by design |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/deposits-owned-by-owner/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | no |
| `triager_reject_probability` | 30% |

## Summary

deposit records nothing per depositor, and withdraw is onlyOwner and pays owner. Fees are not distributed. Third-party deposits are a donation to the owner.

## Detail

- **Contract:** CapitalPool.sol
- **Function:** deposit, withdraw
- **Line:** 58-66
- **Category:** generic: missing accounting / trust
- **Citations:** src/CapitalPool.sol:L58-60, src/CapitalPool.sol:L63-65

## Impact



## Step-by-Step Exploitation

1. user deposits
2. owner withdraws everything

## Proof of Concept

PoC path: `report/POC/deposits-owned-by-owner/Exploit.t.sol`
Reproduce: `report/POC/deposits-owned-by-owner/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/deposits-owned-by-owner/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 113431)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 937.11µs (143.88µs CPU time)
Ran 1 test suite in 4.12ms (937.11µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Track depositor shares and let depositors withdraw their share plus fees.

## Triager rejection reasons (anticipated)

- may be a single-owner liquidity pool by design

## References

- Slither: none


---

# [LOW] LoanReceiver.onFlashLoan checks only msg.sender == pool, so anyone can make the receiver pay fees (not reachable with CapitalPool)

## Bounty Platform Submission Info

- **Target:** src/LoanReceiver.sol
- **Target Description:** logic-and-arithmetics/case-013 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | not reachable with CapitalPool |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

onFlashLoan does not check who initiated the loan. With this pool the callback always goes to msg.sender, so a third party cannot target the receiver; with a standard ERC-3156 lender (receiver parameter) anyone could drain the receiver's balance as fees.

## Detail

- **Contract:** LoanReceiver.sol
- **Function:** onFlashLoan
- **Line:** 33-43
- **Category:** generic
- **Citations:** src/LoanReceiver.sol:L39-42

## Impact



## Step-by-Step Exploitation

1. lender with receiver parameter

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Record the initiator in initiateFlashLoan and check it in the callback.

## Triager rejection reasons (anticipated)

- not reachable with CapitalPool

## References

- Slither: none


---

# [LOW] flashLoan ignores the return value of token.transfer to the borrower and LoanReceiver ignores its repayment transfer result

## Bounty Platform Submission Info

- **Target:** src/CapitalPool.sol
- **Target Description:** logic-and-arithmetics/case-013 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | repayment check still holds the balance |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

With a falsy token the loan transfer may silently fail while stats record the loan.

## Detail

- **Contract:** CapitalPool.sol
- **Function:** flashLoan
- **Line:** 84
- **Category:** generic
- **Citations:** src/CapitalPool.sol:L84

## Impact



## Step-by-Step Exploitation

1. falsy token

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use SafeERC20.

## Triager rejection reasons (anticipated)

- repayment check still holds the balance

## References

- Slither: unchecked-transfer
