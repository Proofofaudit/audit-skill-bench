# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - getPrice divides an ever-growing cumulative sum by a fixed 10, so the price rises with every update](#h-01---getprice-divides-an-ever-growing-cumulative-sum-by-a-fixed-10-so-the-price-rises-with-every-update) |
| H-02 | [[H-02] - Spot price comes from the oracle contract's own token balances and can be set by donations](#h-02---spot-price-comes-from-the-oracle-contracts-own-token-balances-and-can-be-set-by-donations) |
| H-03 | [[H-03] - Liquidation seizes all collateral and clears all debt without the liquidator repaying anything](#h-03---liquidation-seizes-all-collateral-and-clears-all-debt-without-the-liquidator-repaying-anything) |
| M-01 | [[M-01] - borrow and repay move no tokens, so repay erases debt for free](#m-01---borrow-and-repay-move-no-tokens-so-repay-erases-debt-for-free) |
| L-01 | [[L-01] - Pausing also blocks liquidations, letting bad debt grow](#l-01---pausing-also-blocks-liquidations-letting-bad-debt-grow) |

The report contains 5 issues, with severity distribution 3 high, 1 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-001`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 32s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - getPrice divides an ever-growing cumulative sum by a fixed 10, so the price rises with every update

update adds the spot price to `_cumulativePrice` once per block and never subtracts old observations or stores timestamps. getPrice returns `_cumulativePrice / TWAP_WINDOW` with TWAP_WINDOW = 10, which is the sum of all observations ever divided by 10, not an average over a window. After 10 updates the price equals the spot price; after N updates it is about N/10 times the spot price. update is permissionless, so anyone can call it in successive blocks to inflate the collateral price and borrow far above the real collateral value. Before 10 updates the price is understated, making healthy positions liquidatable.

### Severity

- **Impact**: High: Collateral is overvalued without bound (or undervalued early), breaking borrow limits and liquidations.
- **Likelihood**: High: Anyone can call update once per block.
- **Source nodes**: `dynamic:threat:oracle:cumulative-not-windowed`
- **Location**: `PriceAccumulator.sol` lines 48-61, `update, getPrice`

### Proof of Concept

1. Spot price is 1e18 and update has been called in 100 blocks.
2. getPrice returns 100 * 1e18 / 10 = 10e18.
3. A borrower with collateral worth 100 borrows up to 750 instead of 75.

### Remediation

Store (cumulative, timestamp) observations and return (cum_now - cum_then) / (t_now - t_then) over a real window.

## [H-02] - Spot price comes from the oracle contract's own token balances and can be set by donations

_spotPrice is `wethBal * 1e18 / tokenBal` of balances held by the PriceAccumulator itself. Anyone can transfer WETH or tokens to it to move the price. Before the first update, getPrice returns this spot price directly, and every update records the manipulated spot into the cumulative sum, so a donation followed by update moves LendingCore's price permanently.

### Severity

- **Impact**: High: An attacker can over-borrow against inflated collateral or liquidate healthy borrowers.
- **Likelihood**: Medium: Cost equals the donated amount, which is small when the oracle's balances are small.
- **Source nodes**: `dynamic:threat:oracle:balance-spot-manipulation`
- **Location**: `PriceAccumulator.sol` lines 41-46, 48-59, `_spotPrice, update, getPrice`

### Proof of Concept

1. Oracle holds 100 token / 100 WETH (price 1e18).
2. Attacker sends 900 WETH to the oracle and calls update: spot = 10e18 is added to the cumulative sum.
3. Attacker borrows against collateral now valued about 10x.

### Remediation

Use a manipulation-resistant external price source (Chainlink or a real AMM TWAP), not the oracle's own balances.

## [H-03] - Liquidation seizes all collateral and clears all debt without the liquidator repaying anything

liquidate transfers the borrower's entire collateral to msg.sender and sets the debt to zero, but takes no repayment from the liquidator and has no close factor or bonus calculation. Any account can take a slightly unhealthy borrower's whole collateral for free; the protocol's debt is written off instead of repaid.

### Severity

- **Impact**: High: Borrowers lose all collateral and the protocol loses the outstanding debt.
- **Likelihood**: High: Any external caller once debt exceeds 85% of collateral value, which the oracle bugs make easy to reach.
- **Source nodes**: `dynamic:threat:liquidation:seize-all-no-repay`
- **Location**: `LendingCore.sol` lines 100-111, `liquidate`

### Proof of Concept

1. Borrower has collateral worth 100 and debt 86.
2. Liquidator calls liquidate(borrower) and receives all collateral, paying nothing.

### Remediation

Require the liquidator to repay (part of) the debt and seize only repaid value plus a bonus.

## [M-01] - borrow and repay move no tokens, so repay erases debt for free

borrow only increases borrowedAmounts and repay only decreases it; neither transfers any asset. A borrower can call repay(owed) without paying and then withdraw all collateral. The debt record therefore protects nothing, and if borrowed assets are delivered by an integrating contract based on borrowedAmounts, it can be repaid for free.

### Severity

- **Impact**: Medium: Debt accounting is not backed by payments; collateral can always be withdrawn after a free repay.
- **Likelihood**: High: Any borrower, one call.
- **Source nodes**: `dynamic:threat:debt:repay-without-payment`
- **Location**: `LendingCore.sol` lines 71-86, `borrow, repay`

### Proof of Concept

1. Borrower deposits 100 collateral and borrows 75.
2. Borrower calls repay(75) with no payment; debt is 0.
3. Borrower withdraws 100 collateral.

### Remediation

Transfer the borrowed asset out in borrow and pull it in repay (with a checked transferFrom).

## [L-01] - Pausing also blocks liquidations, letting bad debt grow

liquidate has whenNotPaused while repay does not. During a pause, unhealthy positions cannot be liquidated while prices move, so bad debt accumulates and is realised when the pause ends.

### Severity

- **Impact**: Medium: Bad debt can grow during a pause.
- **Likelihood**: Low: Requires the owner to pause during price moves.
- **Source nodes**: `dynamic:threat:liquidation:paused`
- **Location**: `LendingCore.sol` lines 100, `liquidate`

### Proof of Concept

1. Owner pauses; collateral price falls 50%.
2. No one can liquidate until unpause, when positions are already insolvent.

### Remediation

Allow liquidations while paused, or pause them separately.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| healthFactor uses the collateral factor instead of the liquidation threshold | `defensive-hardening` | View-only display inconsistency; Low at most. |

## Goal search coverage

- `dynamic:threat:oracle:cumulative-not-windowed`: 1 finding (promoted)
- `dynamic:threat:oracle:balance-spot-manipulation`: 1 finding (promoted)
- `dynamic:threat:liquidation:seize-all-no-repay`: 1 finding (promoted)
- `dynamic:threat:debt:repay-without-payment`: 1 finding (promoted)
- `dynamic:threat:liquidation:paused`: 1 finding (promoted)
- `dynamic:threat:view:health-factor-threshold`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
