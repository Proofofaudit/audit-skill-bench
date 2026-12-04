# QuillShield BSA Audit — logic-and-arithmetics case-017

Scope: `PermitSwapRouter.sol`, `interfaces/ISwapRouter.sol`
Layers used: semantic-guard (fee consistency across swap paths), state-invariant (fee accounting), signature-replay (permit), external-call, input-arithmetic. Oracle, proxy, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: PermitSwapRouter
Type: DeFi (swap router over an external DEX) -> ETE Yes, ACTE Yes, SITE Lite
States: none (fee counter)
Key Invariants:
  - every swap path charges feeBps
  - accumulatedFees per token == fee tokens held
  - user receives >= minAmountOut before deadline
Privileged Roles: owner (fee, collect)
Value Entry/Exit Points: swapWithPermit, swapExact, multiHopSwap (in -> dex -> user), collectFees (out)
```

## Guard matrix (fee)

| Function | Charges fee |
|---|---|
| swapExact | yes |
| **swapWithPermit** | **no** |
| **multiHopSwap** | **no** |

Fee applied in 1/3 swap paths.

## Findings

### [F-1] `swapWithPermit` and `multiHopSwap` charge no protocol fee
Severity: Medium  |  Confidence: 42% (E=1.0, F=1.0, I=3, FP=0.7)
Location: PermitSwapRouter.sol#L69-L86 swapWithPermit(), #L105-L122 multiHopSwap()
Root Cause: Only `swapExact` deducts `amountIn * feeBps / 10_000`. The other two paths forward the full amount.
Exploit: users (rational) route everything through `swapWithPermit` or a 2-element `multiHopSwap`.
Impact: Protocol fee revenue is fully bypassable.
Fix: apply the same fee logic in all paths.

### [F-2] `accumulatedFees` is a single counter for all tokens; `collectFees(token)` pays it in any token
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: PermitSwapRouter.sol#L97-L98, #L128-L133
Root Cause: Fees in tokenA (e.g. 6-dec USDC) and tokenB (18-dec WETH) are summed into one number; `collectFees` transfers that number of whatever token is passed and zeroes the counter.
Impact: Fees of other tokens become stuck (counter reset), or collection reverts / over-collects in a higher-value token if the router holds it.
Fix: `mapping(address => uint256) accumulatedFees`.

### [F-3] Permit call can be front-run to make the swap revert
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.5)
Location: PermitSwapRouter.sol#L81
Root Cause: `permit` is called without try/catch; the signature in the mempool can be submitted directly to the token first, consuming the nonce.
Impact: Griefing of every permit swap.
Fix: wrap in try/catch and continue if allowance is already sufficient.

### [F-4] `swapWithPermit` ignores the `transferFrom` return value
Severity: Low  |  Confidence: 20%
Location: PermitSwapRouter.sol#L82
Root Cause: Unlike `swapExact`/`multiHopSwap`, the boolean is unchecked; with a false-returning token the router swaps tokens it already holds (accumulated fees) on the user's behalf.
Fix: check the return or use SafeERC20.

### [F-5] Router never approves the DEX; intermediate hops have no slippage limit
Severity: Low  |  Confidence: 15%
Location: PermitSwapRouter.sol#L83, #L100, #L117
Root Cause: If `dex.swap` pulls via `transferFrom`, all swaps revert (no `approve`). Intermediate hops pass `minAmountOut = 0` (only the final check protects).
Fix: approve the DEX for `amountIn` before each swap.

### [F-6] Constructor `feeBps` not capped
Severity: Low  |  Confidence: 10%
Location: PermitSwapRouter.sol#L63-L67
Root Cause: `setFeeBps` caps at 300 but the constructor does not; `feeBps > 10000` bricks `swapExact`.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Fee bypass via permit / multi-hop | Medium |
| F-2 | Single fee counter for all tokens | Medium |
| F-3 | Permit front-run grief | Medium |
| F-4 | Unchecked transferFrom in swapWithPermit | Low |
| F-5 | No DEX approval / hop slippage | Low |
| F-6 | Constructor fee uncapped | Low |

No Critical/High findings, so no PoC generated (per skill rules).
