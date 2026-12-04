# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - flashLoan repayment check subtracts the loan amount, so borrowers keep the principal and only pay the fee](#h-01---flashloan-repayment-check-subtracts-the-loan-amount-so-borrowers-keep-the-principal-and-only-pay-the-fee) |
| L-01 | [[L-01] - flashLoan ignores the token transfer return value](#l-01---flashloan-ignores-the-token-transfer-return-value) |
| L-02 | [[L-02] - Deposits are not recorded, so depositors cannot withdraw and the owner can take all liquidity](#l-02---deposits-are-not-recorded-so-depositors-cannot-withdraw-and-the-owner-can-take-all-liquidity) |

The report contains 3 issues, with severity distribution 1 high, 0 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-013`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 44s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - flashLoan repayment check subtracts the loan amount, so borrowers keep the principal and only pay the fee

After the callback the pool requires `balanceOf(this) >= balanceBefore - amount + fee`. The borrower already received `amount`, so this condition holds when the borrower returns only `fee`. The principal is never required back. Anyone (or any whitelisted account) can borrow up to maxLoanAmount, repay just the 0.3% fee and keep the rest, draining the pool in a few calls.

### Severity

- **Impact**: High: All pool liquidity can be stolen.
- **Likelihood**: High: Any borrower when the whitelist is disabled (the default).
- **Source nodes**: `dynamic:threat:flashloan:repayment-check`
- **Location**: `CapitalPool.sol` lines 80-90, `flashLoan`

### Proof of Concept

1. Pool holds 1000 tokens, maxLoanAmount 1000.
2. Attacker contract calls flashLoan(1000); in onFlashLoan it transfers back only 3 tokens.
3. Check: 3 >= 1000 - 1000 + 3 passes; attacker keeps 997 tokens.

### Remediation

Require `token.balanceOf(address(this)) >= balanceBefore + fee`.

## [L-01] - flashLoan ignores the token transfer return value

`token.transfer(msg.sender, amount)` is not checked. With a token that returns false, the loan is not delivered but the callback runs and the balance check passes, recording fees and loans that never happened.

### Severity

- **Impact**: Low: Accounting of loans and fees is wrong; no loss of funds.
- **Likelihood**: Low: Only for false-returning tokens.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `CapitalPool.sol` lines 84, `flashLoan`

### Proof of Concept

1. Token transfer returns false; flashLoan emits FlashLoanExecuted though nothing was lent.

### Remediation

Revert with TransferFailed when transfer returns false, as deposit and withdraw already do.

## [L-02] - Deposits are not recorded, so depositors cannot withdraw and the owner can take all liquidity

deposit accepts tokens from anyone but records no balance or shares, and only the owner can withdraw, sending any amount to itself. Depositors have no claim to their principal or to flash-loan fees.

### Severity

- **Impact**: Medium: Depositors' funds are fully at the owner's discretion.
- **Likelihood**: Low: Requires the trusted owner to withdraw depositors' funds.
- **Source nodes**: `dynamic:threat:custody:deposits-untracked`
- **Location**: `CapitalPool.sol` lines 58-66, `deposit, withdraw`

### Proof of Concept

1. Alice deposits 500.
2. Alice has no withdraw path; owner withdraws 500 to itself.

### Remediation

Track deposit shares and let depositors redeem principal plus fees.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| LoanReceiver ignores the repayment transfer result | `false-positive` | The pool's balance check reverts the loan if repayment fails; no loss. |

## Goal search coverage

- `dynamic:threat:flashloan:repayment-check`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:custody:deposits-untracked`: 1 finding (promoted)
- `dynamic:threat:receiver:unchecked-repay`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
