# 🔐 contract-auditor — case-008

`DEXRouter.sol` · `interfaces/IDEX.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | swapWithPermit Deadline Check Is Inverted |
| 2 | Medium | Anyone Inflates Token-Agnostic accumulatedFees, Blocking Fee Collection |
| 3 | Medium | swapWithPermitAndSig Returns Input Token Instead Of Output Token |
| 4 | Low | Permit Front-Running Blocks swapWithPermitAndSig |
| 5 | Low | Unbounded Constructor feeBps Bricks Swaps |
| 6 | Info | Swap Functions Move No Tokens And Ignore Configured Fee |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| DEXRouter.sol | 6 / 6 | DFS by Agent 1 (router) |

---

## [Medium] 1. swapWithPermit Deadline Check Is Inverted

> `DEXRouter.swapWithPermit(amountIn, minOut, path, to, deadline)`
>   → `require(block.timestamp >= deadline, "not ready")` → **only executes after the deadline expired**

`DEXRouter.swapWithPermit` · guard: **inverted deadline**

**Precondition** — any caller

**Impact** — swaps submitted before their deadline always revert, while stale transactions held back by a block builder execute after expiry, defeating deadline protection

**Description** — `swapWithPermit` uses `block.timestamp >= deadline` (L97) where the other swaps use `deadline >= block.timestamp` (L81, L116).

**Assumptions** — the function currently moves no tokens (Finding 6); impact applies once it executes real swaps.

```diff
-        require(block.timestamp >= deadline, "not ready");
+        require(block.timestamp <= deadline, "expired");
```

---

## [Medium] 2. Anyone Inflates Token-Agnostic accumulatedFees, Blocking Fee Collection

> `DEXRouter.swapExactTokensForTokens(1e30, 0, path, to, deadline)` (no tokens sent)
>   → `accumulatedFees += amountIn - amountOut`
>     → `collectFees(token)` → `transfer(owner, accumulatedFees)` → **reverts; real fees uncollectable**

`DEXRouter.swapExactTokensForTokens` · guard: **none**

**Precondition** — any EOA; `feeBps > 0`

**Impact** — owner fee collection is permanently blocked (or must be done token by token with a meaningless amount); fees actually kept by `swapWithPermitAndSig` are never counted

**Description** — `swapExactTokensForTokens` increases `accumulatedFees` (L85-86) without receiving any tokens, and `accumulatedFees` is one number shared by all tokens, while `collectFees` transfers that number of whatever `token` the owner names (L138-143).

**Assumptions** — none.

```diff
-    uint256 public accumulatedFees;
+    mapping(address => uint256) public accumulatedFees; // per token, increased only when tokens are received
```

---

## [Medium] 3. swapWithPermitAndSig Returns Input Token Instead Of Output Token

> `DEXRouter.swapWithPermitAndSig(tokenIn, amountIn, minOut, [A, B], to, ...)`
>   → `IERC20Permit(tokenIn).transfer(to, amountOut)` → **user receives tokenIn minus fee, not B**

`DEXRouter.swapWithPermitAndSig` · guard: **SlippageExceeded**

**Precondition** — any user swapping A for B

**Impact** — users pay a fee of `feeBps` and get their own token back; `amountOutMin` is checked against an input-token amount, so slippage protection is meaningless; `tokenIn` need not equal `path[0]`

**Description** — the function never routes through `liquidityPairs` or `path` (L117-123) and sends `tokenIn` to `to`, while the event reports `path[last]` as the output token.

**Assumptions** — assumes a router is expected to deliver `path[path.length - 1]`.

```diff
-        if (!IERC20Permit(tokenIn).transfer(to, amountOut)) revert TransferFailed();
+        require(tokenIn == path[0], "path mismatch");
+        amountOut = _swapThroughPairs(amountIn, path, to); // real pair swaps
```

---

## [Low] 4. Permit Front-Running Blocks swapWithPermitAndSig

> `Attacker: token.permit(user, router, amountIn, deadline, v, r, s)` (copied from mempool)
>   → `DEXRouter.swapWithPermitAndSig()` → `permit()` → **reverts (nonce used)**

`DEXRouter.swapWithPermitAndSig` · guard: **none**

**Precondition** — public mempool

**Impact** — the user's swap reverts (griefing); the allowance remains set

**Description** — `permit` is called unconditionally (L118) instead of in a try/catch with an allowance check.

---

## [Low] 5. Unbounded Constructor feeBps Bricks Swaps

> `DEXRouter.constructor(feeBps > 10000)`
>   → `10_000 - feeBps` → **underflow in every swap**

`DEXRouter.constructor` · guard: **none**

**Precondition** — deployment with a bad value

**Impact** — all swaps revert until the owner calls `setFeeBps`

**Description** — `setFeeBps` caps at 1000 (L146) but the constructor (L69-72) does not.

---

## [Informational] 6. Swap Functions Move No Tokens And Ignore Configured Fee

> `DEXRouter.swapExactTokensForTokens()` / `swapWithPermit()`
>   → compute `amountOut` → emit `SwapExecuted` → **no transfer**

`DEXRouter.swapWithPermit` · guard: **none**

**Precondition** — none (code concern)

**Impact** — integrators see successful swaps and events while no tokens move; `swapWithPermit` uses a hardcoded 3% (L99) instead of `feeBps`

**Description** — neither function (L74-102) transfers tokens or calls a pair.
