# Security Review — PermitSwapRouter

**Scope:** 2 files, 1 contract (PermitSwapRouter.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 2 Medium · 2 Low · 1 Info

A swap router over an external `dex`. Users route swaps via a permit path, a fee-taking `swapExact`, or a `multiHopSwap`; output goes directly to the user from the dex. The only value the router retains is `accumulatedFees` (the `swapExact` fee cut), held in whichever `tokenIn` was swapped. The router is periphery, so the money map is short; the issues are fee-accounting and fee-consistency defects.

## Systemic observations

Fees are summed into one counter across different input tokens, and only one of three swap entrypoints charges a fee.

## M-1. `accumulatedFees` conflates fees across different tokens

**Description:**

`swapExact` accrues `fee` (in the swap's `tokenIn` units) into a single `accumulatedFees` counter (PermitSwapRouter.sol:? swapExact), and `collectFees(token)` transfers `accumulatedFees` units of an owner-chosen `token` (PermitSwapRouter.sol:? collectFees). Fees earned from swaps of different `tokenIn` tokens are added into the same number, so `collectFees(tokenA)` withdraws the *sum* of all tokens' fees denominated in `tokenA`. This over-withdraws `tokenA` (potentially reverting or taking more than the `tokenA` fees actually held) and permanently strands fees held in other tokens.

**Recommended Mitigation:**

Track fees per token (`mapping(address => uint256)`) and collect only that token's balance.

**Fix review:**

## M-2. Fee is charged only on `swapExact`, not on `swapWithPermit`/`multiHopSwap`

**Description:**

`swapExact` takes a `feeBps` cut, but `swapWithPermit` and `multiHopSwap` route the full `amountIn` to the dex with no fee (PermitSwapRouter.sol:? swapWithPermit, multiHopSwap). Users simply use the fee-free paths, so the router collects little or no revenue and the fee is trivially avoidable — an inconsistency that also signals the fee logic is incompletely applied.

**Recommended Mitigation:**

Apply the fee uniformly across all swap entrypoints (or document the intended exemption).

**Fix review:**

## L-1. `multiHopSwap` passes `minAmountOut = 0` to every intermediate hop

**Description:**

`multiHopSwap` calls `dex.swap(..., 0, recipient)` for each hop and only checks the final `amountOut >= minAmountOut` (PermitSwapRouter.sol:? multiHopSwap). Intermediate hops have no per-hop slippage bound, so they are individually sandwichable; the overall bound limits end-to-end loss but each leg is unprotected.

**Recommended Mitigation:**

Derive per-hop minimums, or at least document that only end-to-end slippage is enforced.

**Fix review:**

## L-2. Inconsistent transfer-return handling

**Description:**

`swapWithPermit` ignores the `transferFrom` boolean (PermitSwapRouter.sol:? swapWithPermit) while `swapExact`/`multiHopSwap` check it. Non-standard tokens could silently no-op the pull on the permit path.

**Recommended Mitigation:**

Use `SafeERC20` consistently.

**Fix review:**

## I-1. Router never approves the `dex` for pulled tokens

**Description:**

Each swap pulls `tokenIn` into the router (`transferFrom(msg.sender, address(this), amountIn)`) and then calls `dex.swap`, but the router never approves the `dex`. If the `dex` pulls the input via `transferFrom(router, ...)`, the swap reverts for lack of allowance and the pulled tokens could strand; behavior depends on the external dex's pull semantics (out of scope here).

**Recommended Mitigation:**

Approve the `dex` for `amountIn` (or use permit2-style flows) before `dex.swap`.

**Fix review:**

## Unverified leads

- `permit` front-running on `swapWithPermit` can grief the swap (consumed nonce), a standard permit issue.
