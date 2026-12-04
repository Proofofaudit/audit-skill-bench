# scv-scan report: logic-and-arithmetics case-017

Scope: `src/PermitSwapRouter.sol`, `src/interfaces/ISwapRouter.sol` (pragma ^0.8.0).

### Fee bypass: swapWithPermit charges no protocol fee

**File:** `PermitSwapRouter.sol` L69-L86
**Severity:** Medium

**Description:** `swapExact` takes `feeBps` from `amountIn`, but `swapWithPermit` passes the full `amountIn` to the DEX and adds nothing to `accumulatedFees`. Every user can avoid the fee by using the permit path.

**Recommendation:** Apply the same fee logic in `swapWithPermit` (and in `multiHopSwap`, which also charges nothing).

### accumulatedFees is not tracked per token: collectFees withdraws the wrong asset or amount

**File:** `PermitSwapRouter.sol` L97-L98, L128-L133
**Severity:** Medium

**Description:** Fees from every `tokenIn` go into one `accumulatedFees` number. `collectFees(token)` sends that amount in whichever token the owner names. Fees paid in a low-value token can be withdrawn as the same quantity of a high-value token that is held in the router (for example leftover balances), or `collectFees` reverts when the named token's balance is smaller.

**Recommendation:** Use `mapping(address => uint256) accumulatedFees` keyed by token.

### Unchecked transferFrom in swapWithPermit

**File:** `PermitSwapRouter.sol` L82
**Severity:** Medium

**Description:** The `transferFrom` return value is ignored. With a false-returning token, the swap goes ahead using tokens already in the router (such as accumulated fees), so the caller swaps other people's funds.

**Recommendation:** Check the return value, or use `SafeERC20`.

### Permit front-running griefing

**File:** `PermitSwapRouter.sol` L81
**Severity:** Low

**Description:** `permit` is called without try/catch. A mempool observer can submit the permit first, and the user's `swapWithPermit` then reverts.

**Recommendation:** Wrap `permit` in try/catch and continue if the allowance is already enough.

### feeBps unbounded in constructor; fee-on-transfer not handled

**File:** `PermitSwapRouter.sol` L63-L67, L96-L100
**Severity:** Low

**Description:** The constructor accepts any `feeBps`, while `setFeeBps` caps it at 300. A value above 10000 makes every `swapExact` underflow. Fee-on-transfer tokens make the router swap more than it received.

**Recommendation:** Validate in the constructor, and use the received balance difference.

## Discarded candidates

- Missing slippage: `minAmountOut` and deadlines are enforced on the final output.
- Reentrancy: `nonReentrant` on all swaps.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 3     |
| Low      | 2     |
| Info     | 0     |
