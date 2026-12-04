# Security Review — Size (fixed-rate credit marketplace)

**Scope:** 33 files, entry contract `Size.sol` over action libraries (per src/scope.txt)
**Method:** accounting-first review across 12 attack lenses (sequential fallback: no subagent runtime)
**Findings:** 0 High · 2 Medium · 3 Low · 1 Info

Size is a peer-to-peer fixed-rate lending marketplace. Lenders give `borrowAToken` (USDC deposited into an Aave variable pool and held as a rebasing scaled token); borrowers post `collateralToken` (WETH) and receive cash by selling credit. A loan is a `DebtPosition` (the borrower's `futureValue` owed at a due date) split into one or more `CreditPosition`s (each lender's `credit`); the invariant `Σ credit == futureValue` holds while the loan is ACTIVE. Yield to lenders is the discount between cash paid now and `futureValue` at maturity, plus the Aave liquidity-index growth captured at claim time. When a borrower is underwater, liquidators repay the debt for the collateral; the shortfall, if a position is never liquidated, lands on that loan's lenders.

This is a mature, previously-audited codebase and the entry contract (`Size.sol`) is disciplined about re-checking collateralization after each state-changing action. Several promising leads were killed at Gate 1 by those entrypoint checks (noted below). The surviving items are an oracle/rate liveness dependency, an incentive gap in unprofitable liquidations, and input-validation gaps.

## Systemic observations

Rate and price freshness is a single point of liveness: both the Chainlink feeds (`PriceFeed`) and the manually-pushed variable-pool borrow rate (`setVariablePoolBorrowRate` + `getAdjustedAPR` staleness) can halt core flows if they go stale. Input validation on maker-supplied yield curves is deferred ("validate aprs: N/A").

## M-1. A stale variable-pool borrow rate halts every market order that uses a market-rate multiplier

**Description:**

`getAdjustedAPR` (`src/libraries/YieldCurveLibrary.sol:87`) reverts with `STALE_RATE` when `block.timestamp - variablePoolBorrowRateUpdatedAt > variablePoolBorrowRateStaleRateInterval` for any offer whose `marketRateMultiplier != 0`. That rate is not pulled from a live oracle; it is pushed manually by `setVariablePoolBorrowRate` (`src/Size.sol:120`), gated by `BORROW_RATE_UPDATER_ROLE`. If the updater lapses for longer than the stale interval, every `buyCreditMarket` / `sellCreditMarket` / `liquidateWithReplacement` against a market-rate-linked offer reverts, i.e. a protocol-wide temporary DoS of market borrowing and lending.

- internal pre: offers use a non-zero market-rate multiplier (the intended common case). external pre: the rate updater does not push within the stale interval.
- impact: core matching is unusable until an update; borrowers near maturity cannot roll, lenders cannot enter. No funds lost; bounded in time. Victim: all market participants.

**Recommended Mitigation:**

Source the variable-pool borrow rate from the Aave pool directly (or a Chainlink feed) rather than a manual push, or widen/guard the stale interval and add a keeper watchdog. Document the liveness requirement.

**Fix review:**

## M-2. Unprofitable liquidations charge the liquidator the full `futureValue` while paying only the assigned collateral, so bad debt is not cleared by third parties

**Description:**

In `Liquidate.executeLiquidate` (`src/libraries/actions/Liquidate.sol`), the liquidator always pays `debtPosition.futureValue` in borrow tokens (`:118`), but when `assignedCollateral <= debtInCollateralToken` the liquidator receives only `assignedCollateral` (`:115`), which is worth less than what they paid. A rational third-party liquidator will never call `liquidate` on such a position (even with `minimumCollateralProfit = 0` it is a loss), so deeply-underwater loans are only ever cleared by the lender's own `selfLiquidate` (taken at a loss) or not at all. Until then the loan sits as bad debt against its lenders.

- internal pre: a loan whose assigned collateral has fallen below the debt value (price gap / delayed liquidation). external pre: collateral price drop.
- impact: bad debt persists; the loan's lenders are left short. Rated Medium: the loss ultimately falls on lenders who can self-liquidate, and some bad-debt exposure is an accepted lending-protocol tradeoff, but the missing third-party incentive is a real coverage gap.

**Recommended Mitigation:**

Let the liquidator repay only up to the recoverable value in the unprofitable branch (repay proportional to seized collateral), or socialize the shortfall explicitly, so that liquidation is never a guaranteed loss for the liquidator.

**Fix review:**

## L-1. `PriceFeed.getPrice()` does not reject an unstarted sequencer round (`startedAt == 0`)

**Description:**

`getPrice` (`src/oracle/PriceFeed.sol:64-77`) checks `answer == 1` and the grace period but never checks `startedAt != 0`. During an invalid/first round the sequencer feed can return `startedAt == 0`; then `block.timestamp - 0` is always `> GRACE_PERIOD_TIME`, so the grace check passes and a price is served even though sequencer-up status is unknown. The Chainlink reference implementation rejects `startedAt == 0`.

**Recommended Mitigation:**

Add `if (startedAt == 0) revert ...;` before the grace-period comparison.

**Fix review:**

## L-2. `validateYieldCurve` does not validate `aprs` / `marketRateMultipliers`, so an offer can revert at match time

**Description:**

`validateYieldCurve` (`src/libraries/YieldCurveLibrary.sol:50`) explicitly skips apr and multiplier validation. A maker can set a curve whose net adjusted APR is negative; `getAdjustedAPR` then computes `SafeCast.toUint256(apr + ...)` (`:93`/`:103`) which reverts. Any taker who tries to match that offer reverts, wasting gas and making the offer silently unfillable — a maker-set griefing surface and a confusing failure mode.

**Recommended Mitigation:**

Validate at offer creation that the adjusted APR stays non-negative across the tenor range, or clamp negative results to 0 instead of reverting.

**Fix review:**

## I-1. `Deposit.executeDeposit` credits `address(this).balance` on ETH deposits

**Description:**

When `msg.value > 0`, `executeDeposit` sets `amount = address(this).balance` (`src/libraries/actions/Deposit.sol:69`) rather than `msg.value`, then wraps and credits that full balance. If the contract ever holds stray ETH (forced send, leftover from a prior op), the next ETH depositor is credited with it. In normal operation the contract holds no ETH, so no attack path was established, but tying a user's credit to the contract's whole ETH balance is fragile.

**Recommended Mitigation:**

Credit exactly the wrapped `msg.value`; do not read `address(this).balance`.

**Fix review:**

## Unverified leads

- `AccountingLibrary::repayDebt` — `liquidityIndexAtRepayment` is not set on the `reduceDebtAndCredit` (SelfLiquidate/Compensate) paths. Verified that in those paths `futureValue` reaches 0 only when the matching credit also reaches 0, so `Claim` never divides by zero on a claimable position — could not construct a desync that leaves credit outstanding against a zeroed `futureValue`.
- `Compensate::executeCompensate` (RESERVED_ID) — borrower mints a self-loan to roll debt; `validateUserIsNotUnderwater(msg.sender)` is enforced at the entrypoint but not opening-CR — could not show harm since due date and net debt are unchanged.
- `NonTransferrableScaledToken::transferFrom` — `value -> scaled` rounds down, leaving sub-index dust; could not amplify into a material loss.
