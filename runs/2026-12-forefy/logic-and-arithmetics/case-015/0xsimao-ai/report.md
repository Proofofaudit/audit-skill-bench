# Security Review — BondingCurve / CurveConfig

**Scope:** 3 files, 2 contracts (BondingCurve.sol, CurveConfig.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 1 Medium · 1 Low · 1 Info

`BondingCurve` mints/burns its own token against a `reserve` ERC20, pricing buys on a square-root (Bancor-style, 50% reserve ratio) curve and taking a fee on sells. Tracked totals: `totalSupply`, `reserveBalance`, `accumulatedFees`. The invariant that must hold is that a buy immediately followed by a sell cannot be profitable; the party left short if it is, is every other token holder whose reserve backing is drained. `CurveConfig` holds trade limits and a cooldown.

## Systemic observations

The buy price math is dimensionally mis-scaled, and buys and sells are priced on two different curves.

## H-1. `buy` sqrt pricing is mis-scaled and reverts for normal purchases

**Description:**

`buy` computes `tokensOut = totalSupply * (_sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE) / SCALE` (BondingCurve.sol:63-66). `_sqrt(ratio * SCALE)` equals `sqrt(ratio) * sqrt(SCALE) = sqrt(ratio) * 1000`, but the code subtracts `SCALE = 1_000_000`. For any ratio below ~1e6 (i.e. almost every purchase, since `reserveBalance/(reserveBalance-reserveAmount)` is small unless `reserveAmount` is a hair below the entire reserve), `sqrt(ratio)*1000 - 1_000_000` underflows and reverts (Solidity ≥0.8). To get `sqrt(ratio)*SCALE` the argument must be `ratio * SCALE^2`. So all normal buys after the first revert; the rare buys that don't return a garbage token amount.

Attack path: 1. First buyer mints 1:1 (`totalSupply == 0` branch). 2. Any later `buy` with a sane `reserveAmount` reverts in the subtraction. The curve is unusable.

Impact: core function (buy) bricked / grossly mispriced. High.

**Recommended Mitigation:**

Scale the sqrt correctly, e.g. `_sqrt(ratio * SCALE * SCALE) - SCALE`, and unit-test round trips.

**Fix review:**

## H-2. Buy and sell use different curves, enabling round-trip arbitrage

**Description:**

`buy` prices on the sqrt bonding curve while `sell` pays `reserveOut = reserveBalance * tokenAmount / totalSupply` — a linear pro-rata payout (BondingCurve.sol:76), not the inverse of the buy curve. The two are not inverses, so a buy-then-sell round trip does not conserve value. Once H-1 is fixed, the asymmetry lets an actor extract reserve on each loop (or be systematically shortchanged), breaking the invariant that the curve is arbitrage-neutral and draining the reserve backing of other holders.

**Recommended Mitigation:**

Derive `sell` from the exact inverse of the `buy` curve (the Bancor sale formula for a 50% reserve ratio), so a round trip is value-neutral minus fees.

**Fix review:**

## M-1. `CurveConfig` limits and cooldown are never enforced

**Description:**

`BondingCurve.buy`/`sell` never call `CurveConfig.checkAndRecordTrade`, so `maxBuyAmount`, `maxSellAmount`, and `cooldownPeriod` have no effect (CurveConfig.sol is standalone). Any trade-size and frequency protection the config implies is absent.

**Recommended Mitigation:**

Call `CurveConfig.checkAndRecordTrade` from `buy`/`sell`, or remove the config.

**Fix review:**

## L-1. First buyer sets a 1:1 mint with no minimum

**Description:**

When `totalSupply == 0`, `buy` mints `tokensOut = reserveAmount` (BondingCurve.sol:60). With no minimum seed, a 1-wei first buy sets the curve's starting point, which combined with the broken sqrt math skews all subsequent pricing.

**Recommended Mitigation:**

Seed the curve with a minimum initial reserve/supply.

**Fix review:**

## I-1. Fee accounting reconciles with reserveBalance

**Description:**

`sell` decrements `reserveBalance` by `reserveOut + fee` and accrues `fee` to `accumulatedFees`, which `collectFees` later pays out; the contract balance equals `reserveBalance + accumulatedFees`, so no fee desync was found.

**Recommended Mitigation:**

None required for this item.

**Fix review:**

## Unverified leads

- `spotBuyPrice` shares the mis-scaled sqrt expression, so the public quote is also wrong; same root cause as H-1.
