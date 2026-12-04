# Security Review — StableLending / CollateralOracle

**Scope:** 3 files, 2 contracts (StableLending.sol, CollateralOracle.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 1 Medium · 1 Low · 1 Info

`StableLending` takes native ETH as collateral and lends ETH against it at a 150% collateral ratio, capped by a `debtCeiling`. `CollateralOracle` is a push oracle with a 1-hour staleness guard. Tracked totals: per-user `collateral`/`debt`, `totalDebt`. Collateral and debt are the same asset (ETH) and are compared as raw amounts; the party left short is the pool (other borrowers' collateral) if debt can be cleared without repayment or if positions cannot be revalued.

## Systemic observations

The oracle exists but is never consulted, so collateral is valued at its raw ETH amount, and liquidation never repays debt.

## H-1. `CollateralOracle` is never used; collateral is never revalued, so liquidation cannot fire

**Description:**

`StableLending` computes `maxBorrow = collateral[user] * 100 / COLLATERAL_FACTOR` (StableLending.sol:62, 88, 111) using the raw collateral amount and never calls `CollateralOracle.getPrice()`. There is also no interest accrual on `debt`. Both `borrow` and `withdrawCollateral` enforce `debt <= collateral * 100 / 150` at mutation time, so the invariant `debt <= 2/3 * collateral` always holds and `liquidate`'s trigger `debt[user] > maxBorrow` can never become true. If collateral is intended to be a volatile asset priced by the oracle (which the staleness guard implies), the missing revaluation means an undercollateralized position is never detected and bad debt silently accrues; if collateral really is ETH 1:1, the oracle and the entire liquidation path are dead code.

Impact: the protocol's risk control (liquidation) is inoperative; on any real collateral de-peg the pool accrues unrecoverable bad debt. High.

**Recommended Mitigation:**

Value collateral through `CollateralOracle.getPrice()` (honoring staleness) in `borrow`, `withdrawCollateral`, `liquidate`, and `healthFactor`, and accrue interest so positions can actually cross the liquidation threshold.

**Fix review:**

## M-1. `liquidate` clears debt and seizes all collateral without the liquidator repaying

**Description:**

`liquidate` (StableLending.sol:109) zeroes the borrower's `debt` and sends the borrower's entire `collateral` to the liquidator, decrementing `totalDebt`, but the liquidator sends no ETH to cover the cleared debt. The borrowed ETH (drawn earlier from the pooled balance) is never returned, so the protocol eats the full cleared debt while the liquidator keeps all seized collateral. Even though H-1 makes the trigger currently unreachable, the payout logic is unsound and would leak the pool the moment liquidation is wired to a real price.

**Recommended Mitigation:**

Require the liquidator to repay the outstanding `debt` (via `msg.value`) before seizing collateral, and seize only debt-plus-bonus worth of collateral.

**Fix review:**

## L-1. `CollateralOracle.transferOwnership` has no zero-address check

**Description:**

`transferOwnership` (CollateralOracle.sol:40) sets `owner` with no non-zero validation, so a mistaken zero transfer permanently bricks `setPrice`, freezing the oracle at its last value (which, combined with the staleness guard, would make `getPrice` revert forever after 1 hour).

**Recommended Mitigation:**

Require `newOwner != address(0)` (and consider two-step ownership).

**Fix review:**

## I-1. No interest accrual on debt

**Description:**

`debt` never grows after `borrow`, so borrowers hold positions indefinitely at no cost and the system has no yield. Combined with H-1 this is why positions never become liquidatable. Likely an intentional simplification, flagged for completeness.

**Recommended Mitigation:**

Add per-block/time interest accrual if the model intends a cost of borrowing.

**Fix review:**

## Unverified leads

- `StableLending.borrow` — lends ETH against ETH collateral at 150%, which is economically pointless unless collateral and debt are meant to be different assets; the design intent (and thus whether the oracle omission is the core defect) is a product question.
