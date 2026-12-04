# 🔐 contract-auditor — case-017

`PermitSwapRouter.sol` · `interfaces/ISwapRouter.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Medium | Unchecked transferFrom Lets Callers Swap Router-Held Fees |
| 2 | Medium | swapWithPermit And multiHopSwap Bypass The Fee |
| 3 | Low | Token-Agnostic accumulatedFees Mixes Fee Tokens |
| 4 | Low | Router Never Approves The DEX For Input Tokens |
| 5 | Low | Permit Front-Running Blocks swapWithPermit |
| 6 | Low | Unbounded Constructor feeBps Bricks swapExact |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| PermitSwapRouter.sol | 5 / 5 | DFS by Agent 1 (router); boundary-check of IDex.swap |

---

## [Medium] 1. Unchecked transferFrom Lets Callers Swap Router-Held Fees

> `PermitSwapRouter.swapWithPermit(token, out, amount, 0, ...)` (caller lacks balance)
>   → `transferFrom(msg.sender, router, amount)` returns false (ignored)
>     → `dex.swap(token, out, amount, 0, msg.sender)` → **router's fee balance swapped to caller**

`PermitSwapRouter.swapWithPermit` · guard: **nonReentrant**

**Precondition** — input token returns `false` on failure instead of reverting; router holds that token (fees from `swapExact`)

**Impact** — attacker receives output tokens funded by the router's accumulated fees, up to the router's balance of `tokenIn`

**Description** — `swapWithPermit` ignores the `transferFrom` return value (L82), unlike `swapExact` and `multiHopSwap`, and then has the DEX spend `amountIn` from the router's own balance (L83).

**Assumptions** — requires a false-returning token; fee balance must exist.

```diff
-        IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn);
+        if (!IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
```

---

## [Medium] 2. swapWithPermit And multiHopSwap Bypass The Fee

> `PermitSwapRouter.swapWithPermit()` / `multiHopSwap([A, B], ...)`
>   → `dex.swap(..., amountIn, ...)` → **no fee charged**

`PermitSwapRouter.multiHopSwap` · guard: **none**

**Precondition** — any user

**Impact** — users route around `swapExact` (or use a 2-element path) and pay no protocol fee; fee revenue goes to zero

**Description** — only `swapExact` deducts `feeBps` (L97-99); the other two entry points (L69-86, L105-122) pass the full `amountIn` to the DEX.

**Assumptions** — assumes the fee is meant to apply to all swaps.

```diff
-        currentAmount = amountIn;
+        uint256 fee = amountIn * feeBps / 10_000;
+        accumulatedFees[path[0]] += fee;
+        currentAmount = amountIn - fee;
```

---

## [Low] 3. Token-Agnostic accumulatedFees Mixes Fee Tokens

> `swapExact(tokenA, ...)` → `accumulatedFees += fee` (A units)
>   → `collectFees(tokenB)` → `transfer(owner, accumulatedFees)` → **B paid in A's amount**

`PermitSwapRouter.collectFees` · guard: **onlyOwner**

**Precondition** — fees accrued in more than one token

**Impact** — fees in other tokens become untracked; collection reverts or sends the wrong amount

**Description** — `accumulatedFees` (L36) is one counter for all input tokens and `collectFees` (L128-133) applies it to any token.

---

## [Low] 4. Router Never Approves The DEX For Input Tokens

> `swapExact()` / `swapWithPermit()` / `multiHopSwap()`
>   → `dex.swap(tokenIn, ...)` with router as payer → **revert if DEX pulls via transferFrom**

`PermitSwapRouter.swapExact` · guard: **none**

**Precondition** — the DEX pulls input tokens from `msg.sender` (the usual pattern)

**Impact** — every swap reverts

**Description** — the router holds the tokens but never calls `approve(dex, amount)` before L83, L100 and L117.

---

## [Low] 5. Permit Front-Running Blocks swapWithPermit

> `Attacker: token.permit(user, router, amount, deadline, v, r, s)`
>   → `swapWithPermit()` → `permit()` → **reverts (nonce used)**

`PermitSwapRouter.swapWithPermit` · guard: **none**

**Precondition** — public mempool

**Impact** — user swap reverts (griefing)

**Description** — `permit` is called unconditionally (L81).

---

## [Low] 6. Unbounded Constructor feeBps Bricks swapExact

> `PermitSwapRouter.constructor(feeBps > 10000)`
>   → `amountIn - fee` → **underflow**

`PermitSwapRouter.constructor` · guard: **none**

**Precondition** — bad deployment value

**Impact** — `swapExact` reverts until the owner fixes the fee

**Description** — `setFeeBps` caps at 300 (L136) but the constructor (L63-67) does not.
