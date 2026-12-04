# 🔐 contract-auditor — case-003

`BondMarket.sol` · `BondToken.sol` · `interfaces/IBondMarket.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Unbounded discountBps Gives Free Bonds Or Bricks Market |
| 2 | Medium | Bond Buyers Have No Redemption Path After Issuer Withdraws |
| 3 | Low | Per-Unit Price Rounding Lets Buyers Underpay |
| 4 | Low | Overpaid ETH Is Kept As Issuer Proceeds |
| 5 | Low | Removed Issuer Keeps Control Of Existing Markets |
| 6 | Info | BondToken Redeem Controls Are Unreachable |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| BondMarket.sol | 6 / 6 | DFS by Agent 1 (market lifecycle) |
| BondToken.sol | 3 / 3 | DFS by Agent 1 (mint path) |

---

## [Medium] 1. Unbounded discountBps Gives Free Bonds Or Bricks Market

> `BondMarket.createMarket(price, discountBps, capacity)`
>   → `markets[id] = Market(..., discountBps, ...)`
>     → `purchase()` → `m.price * (10000 - m.discountBps) / 10000` → **ep = 0 or underflow revert**

`BondMarket.createMarket` · guard: **none**

**Precondition** — issuer creates a market with `discountBps >= 10000`

**Impact** — at `discountBps == 10000` any buyer mints the whole capacity for 0 ETH; at `discountBps > 10000` every `purchase` and `effectivePrice` reverts on underflow

**Description** — `createMarket` validates `price` and `capacity` (L61-62) but not `discountBps`, and `purchase` computes `10000 - m.discountBps` (L78), so an out-of-range discount produces a zero price or a permanent revert.

**Assumptions** — depends on an issuer passing an out-of-range value; issuers are admin-authorized but not otherwise constrained.

```diff
         require(capacity > 0, "zero capacity");
+        require(discountBps < 10000, "discount too high");
```

---

## [Medium] 2. Bond Buyers Have No Redemption Path After Issuer Withdraws

> `BondMarket.purchase()` → `settleMarket()` → `withdraw()`
>   → `m.owner.call{value: m.proceeds}` → **all buyer ETH to issuer; BondTokens redeemable for nothing**

`BondMarket.withdraw` · guard: **NotMarketOwner**

**Precondition** — issuer sells bonds, settles at any time and withdraws

**Impact** — buyers lose 100% of what they paid; no on-chain repayment of principal or yield exists

**Description** — `settleMarket` and `withdraw` let the issuer take all proceeds at any time (L86-103) while BondMarket never calls `BondToken.burn` or `setRedeemable` and has no redeem function, so BondTokens carry no claim on any funds.

**Assumptions** — assumes bonds are meant to be redeemable, as the `redeemable` flag (BondToken L10) and `burn` (L36) suggest; an off-chain repayment design would make this a design issue.

```diff
+    function redeem(uint256 marketId, uint256 amount) external {
+        // require maturity/redeemable, burn bonds, pay out from issuer-funded reserve
+    }
```

---

## [Low] 3. Per-Unit Price Rounding Lets Buyers Underpay

> `BondMarket.purchase(marketId, amount)`
>   → `ep = m.price * (10000 - m.discountBps) / 10000` → `msg.value >= ep * amount` → **rounding down per unit**

`BondMarket.purchase` · guard: **none**

**Precondition** — market price is small relative to 10000 (e.g. `price` in wei-scale units)

**Impact** — buyers pay up to 1 wei less per unit; with `price * (10000 - discountBps) < 10000` units are free

**Description** — the discounted price is rounded down per unit before multiplying by `amount` (L78-79) instead of computing `price * amount * (10000 - discountBps) / 10000` and rounding up.

---

## [Low] 4. Overpaid ETH Is Kept As Issuer Proceeds

> `BondMarket.purchase(marketId, amount)` with `msg.value > ep * amount`
>   → `m.proceeds += msg.value` → **excess never refunded**

`BondMarket.purchase` · guard: **none**

**Precondition** — buyer sends more ETH than `ep * amount` (e.g. a UI quotes before a price-affecting change, or rounding)

**Impact** — excess ETH goes to the issuer on `withdraw`

**Description** — `purchase` accepts `msg.value >= ep * amount` (L79) and adds the full `msg.value` to `proceeds` (L81) without refunding the difference.

---

## [Low] 5. Removed Issuer Keeps Control Of Existing Markets

> `BondMarket.removeIssuer(issuer)`
>   → `authorizedIssuers[issuer] = false` → `settleMarket()` / `withdraw()` → **still allowed by m.owner check**

`BondMarket.removeIssuer` · guard: **onlyAdmin**

**Precondition** — admin removes an issuer that has open markets

**Impact** — the removed issuer's markets stay open for purchases and the issuer can still settle and withdraw proceeds

**Description** — `removeIssuer` (L50-53) only blocks new markets; `purchase`, `settleMarket` and `withdraw` check `m.owner` and never `authorizedIssuers`.

---

## [Informational] 6. BondToken Redeem Controls Are Unreachable

> `BondToken.setRedeemable()` / `BondToken.burn()`
>   → owner / bondMarket = BondMarket contract → **no caller exists**

`BondToken.setRedeemable` · guard: **onlyOwner**

**Precondition** — none (code concern)

**Impact** — `redeemable` is always false and `burn` is never called

**Description** — BondToken is deployed by BondMarket, so `Ownable(msg.sender)` (L27) makes BondMarket the owner, and BondMarket has no function that calls `setRedeemable` or `burn`.
