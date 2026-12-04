# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - borrow has no collateral or limit check, so anyone can borrow all deposited ETH](#h-01---borrow-has-no-collateral-or-limit-check-so-anyone-can-borrow-all-deposited-eth) |
| H-02 | [[H-02] - Borrow shares are computed as amount / borrowIndex without 1e18 scaling, truncating debt by up to one index unit](#h-02---borrow-shares-are-computed-as-amount--borrowindex-without-1e18-scaling-truncating-debt-by-up-to-one-index-unit) |
| M-01 | [[M-01] - Depositors never earn the interest borrowers pay](#m-01---depositors-never-earn-the-interest-borrowers-pay) |
| L-01 | [[L-01] - getBorrowBalance divides by 1e18 again and under-reports debt by 1e18](#l-01---getborrowbalance-divides-by-1e18-again-and-under-reports-debt-by-1e18) |
| L-02 | [[L-02] - InterestRateModel is never used; the pool charges a fixed rate regardless of utilization](#l-02---interestratemodel-is-never-used-the-pool-charges-a-fixed-rate-regardless-of-utilization) |

The report contains 5 issues, with severity distribution 2 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-002`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 34s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - borrow has no collateral or limit check, so anyone can borrow all deposited ETH

borrow only checks that the pool holds enough ETH. There is no collateral, credit limit or deposit requirement, so any account can borrow the pool's entire balance and never repay. Depositors' withdrawals then fail with InsufficientLiquidity.

### Severity

- **Impact**: High: All depositor ETH can be taken.
- **Likelihood**: High: Any external account, one call.
- **Source nodes**: `dynamic:threat:auth:borrow-without-collateral`
- **Location**: `LendingPool.sol` lines 87-96, `borrow`

### Proof of Concept

1. Depositors deposit 100 ETH.
2. Attacker calls borrow(100 ether) and receives 100 ETH.
3. Depositors' withdraw reverts.

### Remediation

Require collateral and enforce a borrow limit per account.

## [H-02] - Borrow shares are computed as amount / borrowIndex without 1e18 scaling, truncating debt by up to one index unit

borrowIndex is 1e18-scaled, but borrow computes `shares = amount / borrowIndex` without multiplying by 1e18. Shares are whole units of ~1 ETH: borrowing 0.99 ETH records 0 shares (debt 0), and borrowing 1.99 ETH records 1 share (debt 1 ETH). repay computes owed as `shares * borrowIndex`, so the truncated part is never owed. An attacker can borrow just under borrowIndex wei repeatedly and owe nothing.

### Severity

- **Impact**: High: Borrowed ETH up to about 1 ETH per call is never recorded as debt.
- **Likelihood**: High: Any borrower chooses the amount.
- **Source nodes**: `dynamic:threat:arithmetic:share-scaling`
- **Location**: `LendingPool.sol` lines 90, 100, `borrow, repay`

### Proof of Concept

1. Pool holds 10 ETH; borrowIndex = 1e18.
2. Attacker calls borrow(0.999 ether) ten times; each time shares = 0.
3. borrowShares[attacker] = 0 and repay owes 0.

### Remediation

Use `shares = amount * 1e18 / borrowIndex` (rounded up) and `owed = shares * borrowIndex / 1e18` (rounded up).

## [M-01] - Depositors never earn the interest borrowers pay

accrueInterest grows borrowIndex and totalBorrows, but depositBalances and totalDeposits never change. Interest paid in repay stays in the contract with no way to withdraw it: depositors can only withdraw their principal and there is no owner sweep.

### Severity

- **Impact**: Medium: All interest income is locked; suppliers receive no yield.
- **Likelihood**: High: Every repayment with interest.
- **Source nodes**: `dynamic:threat:yield:depositors-no-interest`
- **Location**: `LendingPool.sol` lines 57-85, `accrueInterest, withdraw`

### Proof of Concept

1. Alice deposits 10 ETH; Bob borrows 10 shares and repays after interest accrues.
2. Alice can withdraw only 10 ETH; the interest stays in the pool forever.

### Remediation

Use deposit shares whose exchange rate includes accrued interest.

## [L-01] - getBorrowBalance divides by 1e18 again and under-reports debt by 1e18

Because shares are not 1e18-scaled, `borrowShares * borrowIndex / 1e18` returns roughly the debt divided by 1e18 (0 for any debt below 1e18 ETH), while repay charges `borrowShares * borrowIndex`. Integrations and users reading the view see near-zero debt and send too little to repay.

### Severity

- **Impact**: Low: View-only mismatch; repay reverts on underpayment.
- **Likelihood**: High: Always.
- **Source nodes**: `dynamic:threat:view:borrow-balance-scaling`
- **Location**: `LendingPool.sol` lines 112-114, `getBorrowBalance`

### Proof of Concept

1. Borrower borrows 5 ETH (5 shares).
2. getBorrowBalance returns 5 wei; repay requires 5 ETH.

### Remediation

Make share scaling consistent across borrow, repay and the view.

## [L-02] - InterestRateModel is never used; the pool charges a fixed rate regardless of utilization

LendingPool accrues at the constant INTEREST_RATE_PER_BLOCK and never calls InterestRateModel. The kink/jump model meant to push utilization down at high usage has no effect, so nothing discourages borrowers from draining liquidity.

### Severity

- **Impact**: Low: Economic control missing; no direct loss on its own.
- **Likelihood**: High: Always.
- **Source nodes**: `dynamic:threat:config:rate-model-unused`
- **Location**: `LendingPool.sol` lines 16, 57-67; InterestRateModel.sol 13-38, `accrueInterest`

### Proof of Concept

1. Utilization reaches 100%.
2. Rate stays 1e12 per block.

### Remediation

Call the rate model with current cash and borrows in accrueInterest (converting its rate to per block).

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Pause blocks depositor withdrawals | `spec-gated` | Whether pause should freeze withdrawals is a product decision; owner-only. |

## Goal search coverage

- `dynamic:threat:auth:borrow-without-collateral`: 1 finding (promoted)
- `dynamic:threat:arithmetic:share-scaling`: 1 finding (promoted)
- `dynamic:threat:view:borrow-balance-scaling`: 1 finding (promoted)
- `dynamic:threat:yield:depositors-no-interest`: 1 finding (promoted)
- `dynamic:threat:config:rate-model-unused`: 1 finding (promoted)
- `dynamic:threat:lifecycle:pause-blocks-withdraw`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
