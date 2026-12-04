# QuillShield BSA Audit — logic-and-arithmetics case-008

Scope: `DEXRouter.sol`, `interfaces/IDEX.sol`
Layers used: semantic-guard (deadline guard consistency), input-arithmetic, state-invariant (fee accounting), signature-replay (permit), external-call, oracle-flashloan (reserves view). Proxy, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: DEXRouter
Type: DeFi (swap router) -> ETE Yes, ACTE Yes, SITE Yes
States: none (stateless router + fee counter)
Key Invariants:
  - swaps execute only before deadline
  - user receives >= amountOutMin of tokenOut = path[last]
  - accumulatedFees == fees actually held, per token
Privileged Roles: owner (pairs, fee, collect)
Value Entry/Exit Points: swapWithPermitAndSig (tokenIn in/out), collectFees (out)
```

## Guard matrix (deadline)

| Function | Deadline check |
|---|---|
| swapExactTokensForTokens | `deadline >= block.timestamp` ✓ |
| swapWithPermitAndSig | `block.timestamp <= swapDeadline` ✓ |
| **swapWithPermit** | `block.timestamp >= deadline` ✗ (inverted) |

## Findings

### [F-1] `swapWithPermit` deadline check is inverted: swaps only run after the deadline has passed
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: DEXRouter.sol#L90-L102, swapWithPermit()
Root Cause: `require(block.timestamp >= deadline, "not ready")` — the opposite of the other two swap functions.
Exploit: 1. User submits with a short deadline expecting expiry protection. 2. Tx reverts before the deadline; any copy executed after it passes, i.e. stale/expired orders are executable (MEV holds them until prices move). Also fixed 3% output ignores `feeBps`.
Impact: Expiry protection removed; trades execute at stale conditions.
Fix: `require(block.timestamp <= deadline, "expired")`.
PoC:
```solidity
vm.expectRevert(bytes("not ready")); router.swapWithPermit(1e18, 0, path, user, block.timestamp + 60);
vm.warp(block.timestamp + 1 days); router.swapWithPermit(1e18, 0, path, user, block.timestamp - 1); // passes
```

### [F-2] Swaps do not move tokens or use pairs; `swapExactTokensForTokens` lets anyone inflate `accumulatedFees`
Severity: High  |  Confidence: 49% (E=1.0, F=0.7, I=4, FP=0.4 -> boosted by impact rule)
Location: DEXRouter.sol#L74-L88, swapExactTokensForTokens(); #L138-L143 collectFees()
Root Cause: No `transferFrom`/pair swap; output is `amountIn * (1 - fee)` of the same nominal value regardless of tokens or reserves. `accumulatedFees += fee` for fees never received, and a single counter mixes all tokens.
Exploit: anyone calls `swapExactTokensForTokens(1e30, 0, path, x, now)` to set `accumulatedFees` huge; `collectFees(token)` then either reverts (DoS) or, for a token the router holds (e.g. in-flight user funds), drains it to the owner.
Impact: Fee accounting meaningless; owner can sweep user tokens; swaps report outputs that never happen.
Fix: route through registered pairs with real transfers; keep `accumulatedFees[token]` updated only on received fees.

### [F-3] `swapWithPermitAndSig` returns `tokenIn` instead of `path[last]` and the fee is not booked
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: DEXRouter.sol#L104-L124
Root Cause: Transfers `amountOut` of `tokenIn` to `to`; `path` is only used for the event; `tokenIn` is not checked against `path[0]`. The fee stays in the router but `accumulatedFees` is not increased.
Impact: Users pay a fee and receive their own token back; fees are untracked.
Fix: perform the swap along `path`, require `path[0] == tokenIn`, book fees per token.

### [F-4] Permit call can be front-run to grief the swap
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.5)
Location: DEXRouter.sol#L118
Root Cause: `permit` is called without try/catch. An observer submits the same permit first; the user's call reverts because the nonce is used.
Fix: wrap `permit` in try/catch and fall back to the existing allowance.

### [F-5] Constructor `feeBps` unbounded
Severity: Low  |  Confidence: 15%
Location: DEXRouter.sol#L69-L72
Root Cause: `setFeeBps` caps at 1000 but the constructor does not; `feeBps > 10000` makes all swaps revert.
Fix: same cap in constructor.

### [F-6] `getPairReserves` returns raw spot reserves (manipulable if used for pricing)
Severity: Info  |  Confidence: 10%
Location: DEXRouter.sol#L132-L136

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Inverted deadline in swapWithPermit | High |
| F-2 | Phantom swaps / inflatable accumulatedFees | High |
| F-3 | Wrong output token, fee unbooked | Medium |
| F-4 | Permit front-run grief | Medium |
| F-5 | Unbounded constructor fee | Low |
| F-6 | Spot reserves view | Info |

PoC written for High findings, not executed (see run.md).
