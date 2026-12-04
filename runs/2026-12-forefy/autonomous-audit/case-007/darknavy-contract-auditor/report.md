# 🔐 contract-auditor — case-007

`AuctionFactory.sol` · `DutchAuction.sol` · `interfaces/IAuction.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Refund Callback Before tokensSold Update Allows Overselling |
| 2 | Medium | Sale Never Closes And Unsold Recovery Is Not One-Shot |
| 3 | Low | Purchase Cost Rounds Down To Zero For Small Amounts |
| 4 | Low | Auctions Are Never Funded And Token Transfers Are Unchecked |
| 5 | Low | Oversold Auction Makes Recovery And Views Revert |
| 6 | Info | AuctionFactory Uses DutchAuction Without Importing It |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| DutchAuction.sol | 4 / 4 | DFS by Agent 1 (sale and settlement) |
| AuctionFactory.sol | 2 / 2 | DFS by Agent 2 (factory) |

---

## [Medium] 1. Refund Callback Before tokensSold Update Allows Overselling

> `DutchAuction.buy(n)` with `msg.value > cost`
>   → `msg.sender.call{value: excess}("")`
>     → `Attacker.receive()` → `DutchAuction.buy(n)` → **sold-out check passes on stale tokensSold**

`DutchAuction.buy` · guard: **none**

**Precondition** — buyer is a contract and overpays; auction is close to sold out (or holds more tokens than `tokensForSale`)

**Impact** — `tokensSold` exceeds `tokensForSale`; extra tokens held by the auction are sold beyond the cap, or with a non-reverting token buyers pay ETH and get nothing; `recoverUnsoldTokens` then underflows forever

**Description** — `buy` checks `tokensSold + tokenAmount <= tokensForSale` (L59), then sends the ETH refund to `msg.sender` (L65) before `tokensSold += tokenAmount` (L68), so the buyer re-enters `buy` and every nested call passes the cap check against the old `tokensSold`.

**Assumptions** — theft of extra tokens requires the auction to hold more than `tokensForSale`; the cap break itself always happens.

```diff
         uint256 excess = msg.value - cost;
+        tokensSold += tokenAmount;
+        require(token.transfer(msg.sender, tokenAmount), "transfer failed");
         if (excess > 0) {
             (bool ok,) = msg.sender.call{value: excess}("");
             require(ok, "refund failed");
         }
-        tokensSold += tokenAmount;
-        token.transfer(msg.sender, tokenAmount);
```

---

## [Medium] 2. Sale Never Closes And Unsold Recovery Is Not One-Shot

> `DutchAuction.recoverUnsoldTokens()` (after end, repeatable)
>   → `token.transfer(seller, tokensForSale - tokensSold)` → `buy()` still open at reservePrice → **buyers pay for already-recovered tokens**

`DutchAuction.recoverUnsoldTokens` · guard: **NotSeller**

**Precondition** — auction duration elapsed

**Impact** — after the seller recovers unsold tokens, `buy` continues at `reservePrice`; buys revert or, with false-returning tokens, take ETH without delivering tokens; the seller can call recovery repeatedly and pull any extra token balance

**Description** — `buy` (L58) never checks `block.timestamp < startTime + duration` or `settled`, and `recoverUnsoldTokens` (L81-89) neither sets `settled` nor reduces the unsold amount, so the declared `settled` flag and `AuctionFinished`/`AlreadySettled` errors are never used.

**Assumptions** — fund loss needs a non-reverting token or an auction holding surplus tokens; otherwise the effect is post-end reverts.

```diff
     function buy(uint256 tokenAmount) external payable {
+        if (block.timestamp >= startTime + duration || settled) revert AuctionFinished();
```

---

## [Low] 3. Purchase Cost Rounds Down To Zero For Small Amounts

> `DutchAuction.buy(tokenAmount)` with `tokenAmount * price < 1e18`
>   → `cost = (tokenAmount * price) / 1e18 = 0` → **tokens for free**

`DutchAuction.buy` · guard: **none**

**Precondition** — `tokenAmount * currentPrice() < 1e18` (realistic for low-decimal tokens or low prices)

**Impact** — buyer receives `tokenAmount` tokens for 0 ETH per call; repeated calls accumulate free tokens, bounded by gas

**Description** — `cost` rounds down (L61) and there is no minimum purchase, so dust-sized purchases are free.

---

## [Low] 4. Auctions Are Never Funded And Token Transfers Are Unchecked

> `AuctionFactory.createAuction(token, ...)` → `new DutchAuction(...)` (no token transfer)
>   → `buy()` → `token.transfer(msg.sender, tokenAmount)` → **return value ignored**

`DutchAuction.buy` · guard: **none**

**Precondition** — seller does not deposit tokens and the token returns `false` on failed transfers

**Impact** — buyers pay ETH and receive no tokens; seller withdraws the ETH via `withdrawProceeds`

**Description** — `createAuction` (L47-54) never pulls `tokensForSale` from the seller, and `buy`/`recoverUnsoldTokens` ignore `transfer` return values (L69, L86).

---

## [Low] 5. Oversold Auction Makes Recovery And Views Revert

> `DutchAuction.recoverUnsoldTokens()` / `remainingTokens()`
>   → `tokensForSale - tokensSold` with `tokensSold > tokensForSale` → **panic revert**

`DutchAuction.recoverUnsoldTokens` · guard: **NotSeller**

**Precondition** — oversell from Finding 1

**Impact** — the seller cannot recover leftover tokens; `remainingTokens` reverts for integrators

**Description** — both functions subtract without guarding against `tokensSold > tokensForSale` (L84, L92).

---

## [Informational] 6. AuctionFactory Uses DutchAuction Without Importing It

> `AuctionFactory.createAuction()`
>   → `new DutchAuction(...)` → **identifier not found (error 7920)**

`AuctionFactory.createAuction` · guard: **none**

**Precondition** — none (code concern)

**Impact** — AuctionFactory.sol does not compile as written

**Description** — `DutchAuction` is referenced at L47 but AuctionFactory.sol only declares `IERC20` and `DutchAuctionLike` and has no `import "./DutchAuction.sol"`.
