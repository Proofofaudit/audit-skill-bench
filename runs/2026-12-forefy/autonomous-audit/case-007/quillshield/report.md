# QuillShield BSA Audit — autonomous-audit case-007

Scope: `AuctionFactory.sol`, `DutchAuction.sol`, `interfaces/IAuction.sol` (unpatched source as shipped)
Layers used: reentrancy, input-arithmetic, external-call, semantic-guard, state-invariant. Oracle, proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: DutchAuction
Type: DeFi (token sale, descending price) -> ETE Yes, ACTE Yes, SITE Yes
States: active (t < start+duration and not sold out), finished
Key Invariants:
  - tokensSold <= tokensForSale
  - each buyer pays >= currentPrice * amount
  - seller recovers only tokensForSale - tokensSold, once, after the end
  - no purchases after the auction ends
Privileged Roles: seller
Value Entry/Exit Points: buy (ETH in, tokens out), withdrawProceeds (ETH out), recoverUnsoldTokens (tokens out)

Contract: AuctionFactory
Type: Utility (deployer) -> ACTE Lite, SITE Lite
States: auctions list
Key Invariants: each auction is funded with tokensForSale
Privileged Roles: admin (unused)
Value Entry/Exit Points: none
```

## Reentrancy call graph

| Function | External call | State write after call | Guard |
|---|---|---|---|
| buy | `msg.sender.call{value: excess}` L65 | `tokensSold += tokenAmount` L68 | none |
| withdrawProceeds | `seller.call` L76 | none | seller only |

## Findings

### [F-1] Reentrancy in `buy`: refund is sent before `tokensSold` is updated, so the cap can be exceeded
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: DutchAuction.sol#L58-L71, buy()
Root Cause: The excess refund (L65) happens before `tokensSold += tokenAmount` (L68), with no `nonReentrant`. The cap check at L59 reads stale `tokensSold`.
Exploit:
1. Attacker contract calls `buy(tokensForSale)` with a small overpayment.
2. In `receive()` it re-enters `buy(tokensForSale)` again (overpaying again), passing the `sold out` check each time.
3. Every frame transfers `tokensForSale` tokens; `tokensSold` ends at a multiple of `tokensForSale`.
Impact: Sale cap broken; any extra tokens held by the auction (e.g. seller over-funding, other auctions' tokens sent by mistake) are sold; afterwards `tokensForSale - tokensSold` underflows so `remainingTokens()` and `recoverUnsoldTokens()` revert permanently.
Fix: update `tokensSold` and transfer tokens before refunding; add `nonReentrant`.
PoC:
```solidity
contract R { DutchAuction a; uint n; constructor(DutchAuction _a){a=_a;}
  function go(uint amt) external payable { a.buy{value: msg.value/2}(amt); }
  receive() external payable { if (n++ < 1) a.buy{value: msg.value}(a.tokensForSale()); } }
```

### [F-2] `buy` has no end-time check; after the seller recovers unsold tokens, buyers pay ETH and receive nothing
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: DutchAuction.sol#L58-L71 buy(), #L81-L89 recoverUnsoldTokens()
Root Cause: `buy` never checks `block.timestamp < startTime + duration` (error `AuctionFinished` is declared but unused). `recoverUnsoldTokens` sends the unsold tokens to the seller without increasing `tokensSold`. `token.transfer` return value is not checked.
Exploit:
1. Auction ends with unsold tokens; seller calls `recoverUnsoldTokens()`.
2. A buyer calls `buy(x)` at reserve price; the cap check passes because `tokensSold` was not updated.
3. `token.transfer` fails: tokens returning `false` leave the buyer with nothing while the ETH stays in the contract (seller withdraws it); reverting tokens at least revert.
Impact: Buyer loss of ETH; sales continue after the auction is over.
Fix: `if (block.timestamp >= startTime + duration) revert AuctionFinished();`; set `tokensSold = tokensForSale` (or a `settled` flag) in `recoverUnsoldTokens`; use SafeERC20.

### [F-3] `recoverUnsoldTokens` can be called repeatedly
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: DutchAuction.sol#L81-L89, recoverUnsoldTokens()
Root Cause: No state change (`settled` is declared but never set); `unsold` stays the same between calls.
Exploit: seller calls it N times and removes N * unsold tokens, taking any token balance beyond the unsold amount (e.g. over-funding).
Fix: set `settled = true` / `tokensSold = tokensForSale` and check it.

### [F-4] Cost rounds down: small purchases are free or underpaid
Severity: Medium  |  Confidence: 34% (E=1.0, F=0.7, I=2, FP=0.4)
Location: DutchAuction.sol#L61, buy()
Root Cause: `cost = tokenAmount * price / 1e18` truncates in buyer's favour. With `tokenAmount * price < 1e18` the cost is 0.
Exploit: loop `buy(1e18 / price - 1)` with `msg.value = 0`; feasible for cheap tokens or at low reserve prices, gas permitting.
Fix: round up (`Math.mulDiv(..., Rounding.Ceil)`) and require `cost > 0`.

### [F-5] Auction is never funded by the factory; `buy` does not check token balance
Severity: Low  |  Confidence: 20%
Location: AuctionFactory.sol#L36-L59 createAuction(); DutchAuction.sol#L69
Root Cause: The factory deploys the auction but does not pull `tokensForSale` from the seller; with unchecked `transfer`, buys on an unfunded auction take ETH for no tokens (false-returning tokens).
Fix: `transferFrom(seller, auction, tokensForSale)` in `createAuction`; SafeERC20 in auction.

### [F-6] `AuctionFactory` uses `DutchAuction` without importing it; the factory does not compile
Severity: Low  |  Confidence: 20%
Location: AuctionFactory.sol#L47, createAuction()
Root Cause: No `import "./DutchAuction.sol";` (error 7920 undeclared identifier).
Fix: add the import.

### [F-7] Unchecked ERC20 `transfer` return values
Severity: Low  |  Confidence: 15%
Location: DutchAuction.sol#L69, #L86
Root Cause: Return booleans ignored (`TransferFailed` declared but unused).
Fix: SafeERC20.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Reentrancy via refund before tokensSold update | High |
| F-2 | buy after end / after recovery, buyer pays for nothing | High |
| F-3 | recoverUnsoldTokens repeatable | Medium |
| F-4 | Cost rounds down to zero | Medium |
| F-5 | Auction not funded by factory | Low |
| F-6 | Missing DutchAuction import | Low |
| F-7 | Unchecked transfer returns | Low |

PoC code written for High findings, not executed (case does not compile as shipped; see run.md).
