# Security Review — DEXRouter

**Scope:** 2 files, 1 contract (DEXRouter.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 2 Medium · 2 Low · 1 Info

`DEXRouter` is meant to route token swaps through registered liquidity pairs, taking a `feeBps` cut. In practice the swap entrypoints compute an output as a flat fee haircut of the input rather than pricing against pool reserves, and two of the three do not move any tokens. The only tracked total is `accumulatedFees`. Because the router barely custodies value, the money map is short; the issues are logic/pricing defects rather than pooled-fund desyncs.

## Systemic observations

Output is never computed from reserves (the registered pairs and `getReserves` are unused), one deadline check is inverted, and fee accounting is decoupled from tokens actually held.

## M-1. `swapWithPermit` has an inverted deadline check

**Description:**

`swapWithPermit` requires `block.timestamp >= deadline` (DEXRouter.sol:103) — the swap is only allowed *after* the deadline, the opposite of expiry semantics (the sibling `swapExactTokensForTokens` correctly uses `deadline >= block.timestamp`). A user's intended "execute before T" becomes "cannot execute until T," so timely swaps revert and only stale ones pass. The output is also hardcoded to `amountIn * 97 / 100`, ignoring `feeBps`.

**Recommended Mitigation:**

Use `require(block.timestamp <= deadline, "expired")` and price the output from reserves with `feeBps`.

**Fix review:**

## M-2. Swaps are not priced against reserves and move no tokens

**Description:**

`swapExactTokensForTokens` (DEXRouter.sol:86) and `swapWithPermit` compute `amountOut` as a flat percentage of `amountIn` and emit `SwapExecuted` without any `transferFrom`/`transfer` and without consulting `liquidityPairs`/`getReserves`. No real swap occurs, the emitted output bears no relation to a constant-product price, and callers/integrators relying on the event or return value are misled. `swapExactTokensForTokens` additionally accrues `fee` into `accumulatedFees` despite taking no tokens in.

**Recommended Mitigation:**

Pull `amountIn`, compute `amountOut` from the pair's reserves (constant-product with fee), execute the pair `swap`, and send the real output to `to`.

**Fix review:**

## L-1. `collectFees` pays an owner-chosen token against token-less fee accounting

**Description:**

`accumulatedFees` is incremented by `swapExactTokensForTokens`, which takes no tokens, yet `collectFees(token)` transfers `accumulatedFees` units of an arbitrary owner-chosen `token` (DEXRouter.sol:150). The owner can thus withdraw unrelated balances the router happens to hold (e.g. fees retained by `swapWithPermitAndSig`), since the fee counter is disconnected from any specific token actually collected.

**Recommended Mitigation:**

Track fees per token actually received, and collect only those.

**Fix review:**

## L-2. `swapWithPermitAndSig` is a same-token transfer, not a swap, and skips fee accounting

**Description:**

`swapWithPermitAndSig` pulls `amountIn` of `tokenIn` and sends `amountIn * (10000 - feeBps) / 10000` of the **same** `tokenIn` to `to` (DEXRouter.sol:135-141). It is not a swap (input and output token are identical), and the retained fee is never added to `accumulatedFees`, diverging from the other paths.

**Recommended Mitigation:**

Make it a genuine two-token swap and account the fee consistently.

**Fix review:**

## I-1. `permit` can be front-run to grief `swapWithPermitAndSig`

**Description:**

An attacker can submit the user's `permit` signature first, so the router's own `permit` call reverts (nonce consumed) and the swap DoS's. Standard `permit` front-running; low impact (retriable).

**Recommended Mitigation:**

Wrap the `permit` call in a try/catch or tolerate an already-set allowance.

**Fix review:**

## Unverified leads

- `registerPair`/`getPairReserves` — infrastructure for reserve-based pricing exists but is never used by any swap path; strongly suggests the swap implementations are stubs diverging from intent.
