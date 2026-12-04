# Security Review — MinimalLending (case-09)

**Scope:** 1 file, 1 contract (`MinimalLending`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 1 High · 2 Medium · 1 Low · 0 Info

A single-asset lending desk. The owner funds the contract with an ERC-20; a borrower posts ETH collateral to `borrow()` and receives tokens, must hold ≥150% collateral at origination, repays principal plus accrued interest via `repayLoan()`, and can be liquidated once collateral value falls to the 110% threshold. Both the borrow check and the liquidation check price ETH collateral through `oracle.getPrice()`. The money model has two load-bearing numbers — the oracle price and the accrued-interest multiplier — and both are weak.

## Money map (summary)

- Assets: ETH collateral held per loan; the owner-supplied ERC-20 lent out and repaid.
- Tracked totals: `loans[borrower]{collateral, principal, startTime}`. No aggregate of outstanding principal or available liquidity is tracked.
- Invariants intended: a borrow is only allowed at ≥150% collateralisation; a position is liquidatable at ≤~110%; repay/liquidate return collateral and clear the loan; lenders earn interest over time.
- Lifecycles: `depositLiquidity → borrow → (accrue interest) → repayLoan | liquidate`.
- Cohorts: the owner/lender (supplies the token liquidity, absorbs bad debt), borrowers, liquidators.

## Findings

### H-1. `borrow`, `isLiquidatable` and `liquidate` price collateral from an unguarded `oracle.getPrice()` spot read

**Description:**

Every collateral valuation — `borrow()`'s `collateralValue = (msg.value * price) / 1e18`, and the same computation in `isLiquidatable()`/`liquidate()` — reads `oracle.getPrice()` with no TWAP, no staleness check, and no deviation bound. If the oracle is manipulable (a spot DEX price is the usual case for this pattern), an attacker inflates the price, borrows far more tokens than their ETH is worth, and lets the loan default — draining the owner's supplied liquidity. The mirror case lets an attacker depress the reported price to force-liquidate healthy borrowers, or inflate it to dodge liquidation of their own underwater loan. Victim: the lender (owner-supplied tokens) and healthy borrowers. Preconditions: ability to move the oracle's reported price, which is cheap for a spot feed.

**Recommended Mitigation:**

Read collateral price from a manipulation-resistant oracle (Chainlink with `updatedAt` staleness and a sanity band, or a TWAP). Reject stale or out-of-band prices.

**Fix review:**

### M-1. Liquidation is unprofitable by construction, so underwater loans are never liquidated and bad debt accrues

**Description:**

`isLiquidatable` returns true when `debt * 100 >= collateralValue * 110`, i.e. once `collateralValue <= debt * 100/110 ≈ 0.909 * debt`. But `liquidate()` requires the liquidator to pay the **full `debt`** in tokens (`token.transferFrom(msg.sender, address(this), debt)`) to receive collateral worth at most ~0.909× that debt, with no discount or bonus in their favour. A rational liquidator never calls it, so positions that cross the threshold sit open, the collateral keeps falling, and the lender eats the shortfall. There is no bad-debt clearing path. This is the classic "liquidation that costs more than it returns" defect; it leaves the protocol insolvent over time.

**Recommended Mitigation:**

Pay the liquidator a bonus: let them repay the debt and seize collateral worth strictly more than they paid (e.g. seize `debt * (1 + bonus)` worth, capped at the posted collateral), and/or allow partial liquidation. Trigger liquidation while collateral still exceeds debt so the incentive exists.

**Fix review:**

### M-2. Interest never accrues within any realistic horizon due to integer truncation in `getCurrentDebt`

**Description:**

`getCurrentDebt` computes `x = (INTEREST_RATE_PER_SECOND * timeElapsed) / scale` with `scale = 1e18` and `INTEREST_RATE_PER_SECOND = 3170979198` (~3.17e9). For `x` to reach even 1, `timeElapsed` must exceed `1e18 / 3.17e9 ≈ 3.15e8` seconds — about ten years. For any realistic loan duration `x` truncates to `0`, so `x2 = x3 = 0` and `expApprox = scale`, making `getCurrentDebt` return exactly `principal`. Interest is effectively never charged: borrowers repay only principal and the lender earns nothing, defeating the interest-rate model. Victim: the lender.

**Recommended Mitigation:**

Scale the rate so the per-second accrual is representable (accumulate `principal * rate * timeElapsed` in higher precision / a RAY-scaled index, as Aave/Compound do), rather than truncating `rate * t / 1e18` to zero before it is used.

**Fix review:**

### L-1. No tracking of outstanding principal or available liquidity; `borrow` can silently under-serve or revert

**Description:**

The contract tracks no aggregate of lent tokens versus available balance. `borrow()` calls `token.transfer(msg.sender, borrowAmount)` and relies on the raw balance; if liquidity is insufficient the transfer reverts (DoS) rather than failing gracefully, and there is no accounting to tell the owner how much is lent out. Minor relative to H-1/M-1.

**Recommended Mitigation:**

Track `totalBorrowed` / available liquidity and check it explicitly before lending.

**Fix review:**

## Unverified leads

- The provided source has an extra `}` after `repayLoan()`; audited as the evidently-intended single contract body. `repayLoan`/`liquidate` delete the loan before the ETH `call` (CEI respected), so no reentrancy drain is present.
