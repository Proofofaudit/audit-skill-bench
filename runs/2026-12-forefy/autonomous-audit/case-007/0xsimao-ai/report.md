# Security Review — AuctionFactory / DutchAuction

**Scope:** 2 files, 2 contracts (AuctionFactory.sol, DutchAuction.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 High · 2 Medium · 1 Low · 1 Info

The protocol runs Dutch auctions. A seller deploys a `DutchAuction` via the factory, specifying a token, a linearly-declining price from `startPrice` to `reservePrice` over `duration`, and `tokensForSale`. Buyers call `buy`, paying ETH at the current price, receiving auction tokens, and getting any overpayment refunded. The seller later withdraws ETH proceeds and recovers unsold tokens. The auction custodies the sale tokens (which must be funded into it) and the ETH paid; buyers are shorted if they pay and receive nothing, and the seller/other buyers are shorted if the token distribution desyncs.

## Systemic observations

`buy` refunds before updating state, token transfer return values are never checked, and nothing escrows `tokensForSale` into the auction at creation.

## H-1. `DutchAuction::buy()` refunds before updating `tokensSold`, enabling reentrancy past the cap

**Description:**

`buy` sends the overpayment with `msg.sender.call{value: excess}("")` (DutchAuction.sol:71) **before** incrementing `tokensSold` and before `token.transfer`. It has no reentrancy guard. The top-of-function check `require(tokensSold + tokenAmount <= tokensForSale)` reads the stale `tokensSold`, so a buyer whose contract re-enters `buy` from the refund callback passes the cap check repeatedly and acquires more tokens than `tokensForSale`, desyncing `tokensSold` from the tokens actually transferred out and letting the attacker take tokens the seller never intended to sell (and that later buyers / `recoverUnsoldTokens` expect to exist).

Attack path: 1. Attacker calls `buy(X)` overpaying so `excess > 0`. 2. The refund triggers the attacker's `receive`, which calls `buy(X)` again; `tokensSold` is still 0, so the cap check passes. 3. Repeat to drain the auction's token balance beyond `tokensForSale`.

Impact: theft of auction tokens / accounting desync on `tokensSold`. High.

**Recommended Mitigation:**

Apply checks-effects-interactions — update `tokensSold` and transfer tokens before refunding — and add a `nonReentrant` guard.

**Fix review:**

## M-1. Token transfer return values are unchecked, and no funding escrows the sale tokens

**Description:**

`buy` (DutchAuction.sol:76) and `recoverUnsoldTokens` (DutchAuction.sol:93) call `token.transfer(...)` without checking the boolean and without `SafeERC20`. Nothing in the constructor or factory pulls `tokensForSale` into the auction, so the auction only holds tokens if the seller sends them manually. If the auction is underfunded (or the token is no-revert-on-failure / fee-on-transfer), `token.transfer` to the buyer silently returns false: the buyer's ETH is taken and `tokensSold` is incremented, but the buyer receives fewer or no tokens.

**Recommended Mitigation:**

Use `SafeERC20.safeTransfer`, and escrow `tokensForSale` via `transferFrom(seller, auction, tokensForSale)` at creation (checking the received amount) before the auction opens.

**Fix review:**

## M-2. `withdrawProceeds()` can be called mid-auction and ignores pending obligations

**Description:**

`withdrawProceeds` (DutchAuction.sol:82) lets the seller pull `address(this).balance` at any time, including before the auction ends. The `settled` flag is declared but never set or checked, so there is no state gate. While no explicit refund is pending in the current flow, draining the balance mid-auction removes the safety margin for the refund path in `buy` and means proceeds accounting is not tied to auction completion.

**Recommended Mitigation:**

Gate `withdrawProceeds` behind auction end (`block.timestamp >= startTime + duration` or sold out) and set/check the `settled` flag.

**Fix review:**

## L-1. `buy()` cost truncates to the buyer's favor and can reach zero

**Description:**

`cost = (tokenAmount * price) / 1e18` (DutchAuction.sol:68) rounds down. For a small `tokenAmount` where `tokenAmount * price < 1e18`, `cost` is 0 and the buyer receives tokens for free; in general the buyer underpays the truncated remainder each call.

**Recommended Mitigation:**

Round the cost up (ceiling division) and/or require `cost > 0`.

**Fix review:**

## I-1. `settled` is declared but never used

**Description:**

`DutchAuction.settled` is never written or read, so the "already settled" concept is unenforced. Dead state that should either gate `withdrawProceeds`/`recoverUnsoldTokens` or be removed.

**Recommended Mitigation:**

Wire `settled` into the settlement paths or delete it.

**Fix review:**

## Unverified leads

- `DutchAuction` — after `duration`, both `buy` (at `reservePrice`) and `recoverUnsoldTokens` are open, so a late buyer and the seller race for the same unsold tokens; impact depends on intended end-of-auction semantics.
