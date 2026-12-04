# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - BondingCurve keeps no per-holder balances, so anyone can sell tokens they never bought and drain the reserve](#h-01---bondingcurve-keeps-no-per-holder-balances-so-anyone-can-sell-tokens-they-never-bought-and-drain-the-reserve) |
| M-01 | [[M-01] - buy takes the square root of a ratio scaled by 1e6 instead of 1e12, so every buy after the first reverts](#m-01---buy-takes-the-square-root-of-a-ratio-scaled-by-1e6-instead-of-1e12-so-every-buy-after-the-first-reverts) |
| M-02 | [[M-02] - buy ignores the transferFrom return value](#m-02---buy-ignores-the-transferfrom-return-value) |
| M-03 | [[M-03] - sell pays out pro rata to the reserve instead of along the curve, so buy and sell prices are inconsistent](#m-03---sell-pays-out-pro-rata-to-the-reserve-instead-of-along-the-curve-so-buy-and-sell-prices-are-inconsistent) |
| L-01 | [[L-01] - CurveConfig trade limits are never enforced and checkAndRecordTrade is callable by anyone](#l-01---curveconfig-trade-limits-are-never-enforced-and-checkandrecordtrade-is-callable-by-anyone) |

The report contains 5 issues, with severity distribution 1 high, 3 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-015`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 34s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - BondingCurve keeps no per-holder balances, so anyone can sell tokens they never bought and drain the reserve

buy only increases the global totalSupply and sell only checks `tokenAmount <= totalSupply`. No balance is credited to the buyer or debited from the seller and no token is minted or burned. Any account can call sell(totalSupply, 0) and receive the whole reserve, minus the fee.

### Severity

- **Impact**: High: All reserve tokens deposited by buyers can be stolen.
- **Likelihood**: High: Any external account, one call.
- **Source nodes**: `dynamic:threat:token:no-holder-balances`
- **Location**: `BondingCurve.sol` lines 53-79, `buy, sell`

### Proof of Concept

1. Alice buys with 1000 reserve; totalSupply = 1000.
2. Attacker, who never bought, calls sell(1000, 0) and receives 1000 minus fee.

### Remediation

Mint ERC20 curve tokens to buyers and burn them from the seller in sell.

## [M-01] - buy takes the square root of a ratio scaled by 1e6 instead of 1e12, so every buy after the first reverts

`_sqrt(reserveBalance * SCALE / oldReserve)` returns a value scaled by sqrt(1e6) = 1e3, but the code subtracts SCALE = 1e6. The subtraction underflows unless the reserve grows by a factor of 1e6 in one buy, so after the first purchase buy reverts for any normal amount and spotBuyPrice reverts as well. The curve is unusable for new buyers, and an attacker can drain the reserve deposited by the first buyer only.

### Severity

- **Impact**: Medium: Purchases are blocked after the first one; the curve cannot operate.
- **Likelihood**: High: Every second and later buy.
- **Source nodes**: `dynamic:threat:curve:sqrt-scaling`
- **Location**: `BondingCurve.sol` lines 59-61, 86-90, `buy, spotBuyPrice`

### Proof of Concept

1. First buy of 1000 succeeds.
2. Second buy of 1000: ratio = 2e6, sqrt = 1414, 1414 - 1e6 underflows and reverts.

### Remediation

Use `_sqrt(newReserve * SCALE * SCALE / oldReserve) - SCALE` (Bancor formula with matching scale).

## [M-02] - buy ignores the transferFrom return value

buy does not check the bool returned by `reserve.transferFrom`. With a reserve token that returns false, reserveBalance and totalSupply grow without any tokens being paid, and sell then pays real reserve for them.

### Severity

- **Impact**: High: Free supply can be sold for other buyers' reserve.
- **Likelihood**: Low: Only with a false-returning reserve token.
- **Source nodes**: `dynamic:threat:token:unchecked-transferfrom`
- **Location**: `BondingCurve.sol` lines 54-55, `buy`

### Proof of Concept

1. Reserve token returns false on failed transferFrom.
2. Attacker buys without balance, then sells for real reserve.

### Remediation

Revert with TransferFailed when transferFrom returns false, as sell does.

## [M-03] - sell pays out pro rata to the reserve instead of along the curve, so buy and sell prices are inconsistent

sell returns `reserveBalance * tokenAmount / totalSupply`, a linear redemption, while buy uses a square-root (reserve ratio 50%) curve. The two directions are not inverses, so a round trip does not return to the starting point and early buyers can be diluted or gain at others' expense depending on order.

### Severity

- **Impact**: Medium: Pricing is economically inconsistent; value moves between participants.
- **Likelihood**: Medium: Any trader trading both directions.
- **Source nodes**: `dynamic:threat:curve:sell-not-curve`
- **Location**: `BondingCurve.sol` lines 68-79, 92-95, `sell, spotSellPrice`

### Proof of Concept

1. Compare spotBuyPrice for a reserve amount and spotSellPrice for the resulting tokens; they differ beyond the fee.

### Remediation

Use the inverse Bancor formula for sell: reserve * (1 - (1 - amount/supply)^(1/ratio)).

## [L-01] - CurveConfig trade limits are never enforced and checkAndRecordTrade is callable by anyone

BondingCurve never calls CurveConfig, so maxBuyAmount, maxSellAmount and the cooldown have no effect. checkAndRecordTrade itself has no access control, so if it were integrated any account could set lastTradeTime for any trader and keep them in cooldown.

### Severity

- **Impact**: Low: Configured risk limits do nothing.
- **Likelihood**: High: Always.
- **Source nodes**: `dynamic:threat:config:curve-config-unused`
- **Location**: `CurveConfig.sol` lines 33-41, `checkAndRecordTrade`

### Proof of Concept

1. Owner sets maxBuyAmount = 100.
2. buy(1000) on BondingCurve is not limited.

### Remediation

Call CurveConfig from buy/sell and restrict checkAndRecordTrade to the curve contract.

## Non-production outcomes

None.

## Goal search coverage

- `dynamic:threat:token:no-holder-balances`: 1 finding (promoted)
- `dynamic:threat:curve:sqrt-scaling`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transferfrom`: 1 finding (promoted)
- `dynamic:threat:curve:sell-not-curve`: 1 finding (promoted)
- `dynamic:threat:config:curve-config-unused`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
