# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - StableLending never uses CollateralOracle, so collateral is valued 1:1 with debt regardless of price](#h-01---stablelending-never-uses-collateraloracle-so-collateral-is-valued-11-with-debt-regardless-of-price) |
| H-02 | [[H-02] - liquidate gives the liquidator all collateral and erases the debt without any repayment](#h-02---liquidate-gives-the-liquidator-all-collateral-and-erases-the-debt-without-any-repayment) |
| L-01 | [[L-01] - repay reverts on any overpayment, so borrowers cannot reliably repay in full](#l-01---repay-reverts-on-any-overpayment-so-borrowers-cannot-reliably-repay-in-full) |

The report contains 3 issues, with severity distribution 2 high, 0 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-006`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `1m 0s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - StableLending never uses CollateralOracle, so collateral is valued 1:1 with debt regardless of price

borrow, withdrawCollateral and liquidate compute `collateral * 100 / COLLATERAL_FACTOR` directly on the raw ETH amount. CollateralOracle (with its staleness check) is never read, so the collateral price has no effect. If the debt asset is meant to be a stable unit, borrowers can borrow against ETH at a fixed price that does not track the market, and positions never become liquidatable when the collateral price falls, leaving the protocol with bad debt.

### Severity

- **Impact**: High: Borrows are not limited by real collateral value; price drops create bad debt that cannot be liquidated.
- **Likelihood**: Medium: Any collateral price move away from the implicit 1:1 value.
- **Source nodes**: `dynamic:threat:oracle:not-integrated`
- **Location**: `StableLending.sol` lines 54-63, 72-93, `borrow, withdrawCollateral, liquidate`

### Proof of Concept

1. Oracle price of collateral falls 50%.
2. maxBorrow and liquidation thresholds are unchanged; under-collateralized positions cannot be liquidated.

### Remediation

Multiply collateral by `oracle.getPrice()` (with correct decimals) in every collateral-value computation.

## [H-02] - liquidate gives the liquidator all collateral and erases the debt without any repayment

liquidate is payable-less: the liquidator pays nothing, receives the borrower's entire collateral and the debt is deleted from totalDebt. The borrowed funds are never returned to the pool, so every liquidation is a pure loss for the lenders' liquidity and a windfall for the liquidator; borrowers lose all collateral even when only slightly under water.

### Severity

- **Impact**: High: Pool liquidity equal to the debt is lost and borrowers lose their full collateral.
- **Likelihood**: Medium: Any caller once a position is liquidatable.
- **Source nodes**: `dynamic:threat:liquidation:seize-all-no-repay`
- **Location**: `StableLending.sol` lines 82-93, `liquidate`

### Proof of Concept

1. Borrower's debt exceeds collateral * 100 / 150.
2. Liquidator calls liquidate(borrower) with no ETH and receives all collateral; debt is set to 0.

### Remediation

Make liquidate payable, require repayment of the debt (or a close-factor portion) and seize only the matching collateral plus a bonus.

## [L-01] - repay reverts on any overpayment, so borrowers cannot reliably repay in full

repay reverts with Overpayment when msg.value exceeds the debt instead of refunding the excess. Exact full repayment is possible, but contract integrations or users sending a rounded amount fail.

### Severity

- **Impact**: Low: Inconvenience; no funds lost.
- **Likelihood**: Medium: Common when repaying the whole debt.
- **Source nodes**: `dynamic:threat:debt:repay-overpayment-revert`
- **Location**: `StableLending.sol` lines 65-70, `repay`

### Proof of Concept

1. Debt is 1 ETH; Borrower sends 1.01 ETH; the call reverts.

### Remediation

Cap repayment at the debt and refund the excess.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| CollateralOracle.transferOwnership accepts the zero address | `defensive-hardening` | Admin input mistake; Low at most. |

## Goal search coverage

- `dynamic:threat:oracle:not-integrated`: 1 finding (promoted)
- `dynamic:threat:liquidation:seize-all-no-repay`: 1 finding (promoted)
- `dynamic:threat:debt:repay-overpayment-revert`: 1 finding (promoted)
- `dynamic:threat:config:ownership-zero-address`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
