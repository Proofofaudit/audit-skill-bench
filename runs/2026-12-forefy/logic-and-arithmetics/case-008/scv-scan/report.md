# scv-scan report: logic-and-arithmetics case-008

Scope: `src/DEXRouter.sol`, `src/interfaces/IDEX.sol` (pragma ^0.8.0).

### Requirement Violation: swapWithPermit deadline check is inverted

**File:** `DEXRouter.sol` L90-L102
**Severity:** Medium

**Description:** `require(block.timestamp >= deadline, "not ready")` accepts only expired deadlines and rejects valid ones. The deadline therefore gives no protection: any stale transaction can still execute, and a user who passes a future deadline as intended always gets a revert. The function also ignores `feeBps` and uses a hard-coded 3% cut.

**Code:**
```solidity
require(block.timestamp >= deadline, "not ready");
...
amountOut = amountIn * 97 / 100;
```

**Recommendation:** `require(block.timestamp <= deadline, "expired")` and use `feeBps`.

### swapExactTokensForTokens moves no tokens but accrues fees that anyone can inflate

**File:** `DEXRouter.sol` L74-L88, L138-L143
**Severity:** High

**Description:** `swapExactTokensForTokens` performs no transfers and never calls a pair, yet it adds `amountIn - amountOut` to `accumulatedFees`. Anyone can call it with any `amountIn` to inflate `accumulatedFees` at no cost. `collectFees(token)` then sends `accumulatedFees` of any token the owner chooses. Fees are a single number not tied to any token, so the owner can withdraw tokens users sent in, and `accumulatedFees` far above the real balance makes `collectFees` revert.

**Code:**
```solidity
uint256 fee = amountIn - amountOut;
accumulatedFees += fee;
...
if (!IERC20(token).transfer(owner, fees)) revert TransferFailed();
```

**Recommendation:** Execute the swap through the registered pair, and track fees per token from tokens actually received.

### swapWithPermitAndSig returns the input token instead of swapping; path and tokenIn are unrelated

**File:** `DEXRouter.sol` L104-L124
**Severity:** Medium

**Description:** The function pulls `amountIn` of `tokenIn` and sends `amountOut` of the same `tokenIn` to `to`. No swap happens, and the fee portion stays in the router without being added to `accumulatedFees`. `path` is never checked against `tokenIn`, so the emitted `SwapExecuted` event can claim a different pair.

**Recommendation:** Route through the pair for `path`, require `path[0] == tokenIn`, and send `path[last]`.

### Permit front-running griefing

**File:** `DEXRouter.sol` L118
**Severity:** Low

**Description:** The `permit` call is not wrapped in try/catch. Anyone who sees the signature in the mempool can call `permit` first, and the user's swap then reverts.

**Recommendation:** Wrap `permit` in try/catch and fall back to the existing allowance.

### feeBps not validated in constructor

**File:** `DEXRouter.sol` L69-L72
**Severity:** Low

**Description:** The constructor accepts any `_feeBps`. A value above 10000 makes every swap underflow and revert. `setFeeBps` caps the fee at 1000, but the constructor does not.

**Recommendation:** Apply the same `<= 1000` check in the constructor.

## Discarded candidates

- Reentrancy: `nonReentrant` on all swaps.
- Signature replay: permit nonces are enforced by the token.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 2     |
| Low      | 2     |
| Info     | 0     |
