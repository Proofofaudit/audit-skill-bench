# Security Review — BondMarket / BondToken

**Scope:** 2 files, 2 contracts (BondMarket.sol, BondToken.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 2 Medium · 1 Low · 1 Info

The protocol is a primary bond sale. An authorized issuer creates a market with a `price`, a `discountBps` discount, and a `capacity`. Buyers call `purchase`, paying ETH at the discounted effective price and receiving freshly minted `BondToken`s. Proceeds accumulate per market and the market owner withdraws them after settling. Tracked totals are `m.sold` (bonds issued) and `m.proceeds` (ETH collected); `BondMarket` custodies the pooled ETH across all markets. Buyers hand over ETH and receive bond tokens; the issuer collects the ETH.

## Systemic observations

Effective-price math divides before validating bounds, and nothing in scope lets a buyer redeem a `BondToken`, so the bond's value is entirely off-chain.

## M-1. `purchase()` effective price can round to zero, minting bonds for free

**Description:**

`purchase` computes `ep = m.price * (10000 - m.discountBps) / 10000` (BondMarket.sol:78) and only requires `msg.value >= ep * amount`. With a small `price` and a large `discountBps`, integer truncation drives `ep` to 0 (e.g. `price = 1`, `discountBps = 9999` → `ep = 1 * 1 / 10000 = 0`). A buyer then passes `msg.value = 0` and mints `amount` bonds up to `capacity` at no cost, while `m.sold` and `m.proceeds` record the sale honestly. More generally the per-bond truncation lets buyers underpay by the rounded-off remainder on every purchase. Impact is bounded by the absence of an on-chain redemption path, but any off-chain value assigned to the bond is extractable for free.

**Recommended Mitigation:**

Require `ep > 0` (or `ep * amount > 0`) in `purchase`, and consider rounding the required payment up with `mulDiv`-style ceiling division.

**Fix review:**

## M-2. `createMarket()` does not bound `discountBps`, bricking the market

**Description:**

`createMarket` validates `price > 0` and `capacity > 0` but not `discountBps <= 10000` (BondMarket.sol:58). A market created with `discountBps > 10000` makes `10000 - m.discountBps` underflow and revert (Solidity ≥0.8) in both `purchase` and `effectivePrice`, so the market is permanently unusable. Self-inflicted by the issuer, but it is a silent foot-gun with no recovery.

**Recommended Mitigation:**

Require `discountBps <= 10000` in `createMarket`.

**Fix review:**

## L-1. `purchase()` keeps buyer overpayment with no refund

**Description:**

`purchase` adds the entire `msg.value` to `m.proceeds` (BondMarket.sol:81) regardless of the required `ep * amount`, and never refunds the excess. A buyer who overpays loses the surplus to the issuer. The buyer controls `msg.value`, so the blast radius is contained to careless callers.

**Recommended Mitigation:**

Credit only `ep * amount` to proceeds and refund `msg.value - ep*amount`, or require exact payment.

**Fix review:**

## I-1. Bonds have no redemption or burn path in scope

**Description:**

`BondToken.mint`/`burn` are `onlyBondMarket`, but `BondMarket` never calls `burn` and exposes no redeem function, and `setRedeemable` is `onlyOwner` where the owner is `BondMarket`, which never calls it. Buyers' ETH flows to the issuer on `withdraw`, while the minted bonds carry no on-chain claim. If redemption was intended, the path is missing; if the sale is primary-only, this should be documented.

**Recommended Mitigation:**

Add the intended redemption path, or document that bonds are settled off-chain.

**Fix review:**

## Unverified leads

- `BondMarket::withdraw` — proceeds are pooled as ETH held by `BondMarket` across all markets but withdrawn per-market from `m.proceeds`; no cross-market accounting drift found, but the shared balance is worth a dedicated invariant check if more exit paths are added.
