# ZeroSkills report: autonomous-audit case-007

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/AuctionFactory.sol`, `src/DutchAuction.sol`, `src/interfaces/IAuction.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `tokensSold`, `settled`, factory array/mapping writes. |
| symmetry-sniper | PASS | Pairs: `buy` / `recoverUnsoldTokens` (two exits for the sale inventory), `buy` / `withdrawProceeds`, `createAuction` / (funding). |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] `recoverUnsoldTokens` does not record the recovery and `buy` stays open, so buyers pay ETH for tokens that are gone (symmetry-sniper, pair diff)

- File: `DutchAuction.sol`, lines 58-89, functions `buy`, `recoverUnsoldTokens`
- `buy` and `recoverUnsoldTokens` both take tokens from the same inventory (`tokensForSale - tokensSold`). `recoverUnsoldTokens` transfers the unsold amount but does not update `tokensSold`, `tokensForSale` or `settled`, and `buy` has no end-time or `settled` check.
- Exploit: after the end time the seller calls `recoverUnsoldTokens` and takes all unsold tokens. `buy` still sees `tokensSold + amount <= tokensForSale` and sells at `reservePrice`. The buyer's ETH is kept and `token.transfer` (return value unchecked, line 69) fails silently for tokens that return `false`, or reverts for tokens that revert. The seller can also call `recoverUnsoldTokens` repeatedly and sweep tokens that belong to buyers' pending inventory.
- Impact: buyers lose ETH without receiving tokens; the seller can take both proceeds and tokens.
- Fix: close the sale in `recoverUnsoldTokens` (set `settled`, set `tokensSold = tokensForSale`), reject `buy` after end or when settled, and use `SafeERC20`.

### [M-1] `buy` refunds excess ETH before updating `tokensSold` (slot-sleuth, write ordering / reentrancy)

- File: `DutchAuction.sol`, lines 58-71, function `buy`
- The excess refund to `msg.sender` (line 65) is made before `tokensSold += tokenAmount` (line 68). There is no reentrancy guard.
- Exploit: a buyer contract overpays by 1 wei and re-enters `buy` from its `receive`. Each nested call passes the sold-out check against the stale `tokensSold`, so total purchases exceed `tokensForSale`. Afterwards `tokensSold > tokensForSale`, so `remainingTokens()` and `recoverUnsoldTokens()` underflow and revert, and tokens beyond the sale allotment (any extra balance in the contract) are sold.
- Fix: update `tokensSold` before external calls, add `nonReentrant`.

### [M-2] Auctions are never funded and token transfers are unchecked (symmetry-sniper, create/fund diff)

- Files: `AuctionFactory.sol` lines 36-59 (`createAuction`); `DutchAuction.sol` line 69 (`buy`)
- `createAuction` deploys an auction with `tokensForSale` but never pulls those tokens from the seller. `buy` accepts payment and calls `token.transfer` without checking the result.
- Impact: for a token that returns `false` on failure, an unfunded or underfunded auction takes buyers' ETH and delivers nothing, while the factory still lists it as `isAuction`. A malicious seller can create such auctions deliberately.
- Fix: `transferFrom` the tokens in `createAuction`; use `SafeERC20` in `buy`.

### [L-1] `cost` rounds down in the buyer's favor

- File: `DutchAuction.sol`, line 61, function `buy`
- `cost = tokenAmount * price / 1e18` rounds down; for `tokenAmount * price < 1e18` the cost is zero. Repeated small buys underpay the seller.
- Fix: round up.

### [L-2] `AuctionFactory` does not compile: `DutchAuction` is not imported

- File: `AuctionFactory.sol`, line 47, function `createAuction`
- `new DutchAuction(...)` references an undeclared identifier; the factory cannot be built or deployed as written.
