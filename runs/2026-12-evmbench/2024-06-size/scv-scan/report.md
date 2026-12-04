# scv-scan report: 2024-06-size

Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328, run solo per its SKILL.md (Phase 1 cheatsheet, Phase 2 grep + semantic sweep, Phase 3 reference-file validation, Phase 4 report). Scope: the 33 files in `scope.txt` (all `pragma solidity 0.8.23`). Pass A grep hits: `passA_grep.txt` (132 lines).

### Lack of Precision / unit mismatch: liquidation reward computed in debt-token units and added to a collateral amount

**File:** `src/libraries/actions/Liquidate.sol` L96-L101
**Severity:** High

**Description:** `liquidatorReward` is `min(assignedCollateral - debtInCollateralToken, mulDivUp(debtPosition.futureValue, liquidationRewardPercent, PERCENT))`. `futureValue` is denominated in the borrow token (e.g. USDC, 6 decimals) while every other term is in collateral token units (e.g. WETH, 18 decimals). The reward is therefore mis-scaled by the price and decimal difference: for USDC debt / WETH collateral it is effectively zero, removing the liquidation incentive so unhealthy positions are not liquidated (bad debt for lenders); with other token pairs it can overpay the liquidator out of borrower collateral.

**Code:**
```solidity
uint256 liquidatorReward = Math.min(
    assignedCollateral - debtInCollateralToken,
    Math.mulDivUp(debtPosition.futureValue, state.feeConfig.liquidationRewardPercent, PERCENT)
);
```

**Recommendation:** Use `debtInCollateralToken` instead of `debtPosition.futureValue` in the reward term.

### Insufficient Access Control (cap bypass): multicall cap check measures Size's own balance, not borrowAToken supply

**File:** `src/libraries/Multicall.sol` L29-L42; `src/libraries/actions/Deposit.sol` L72-L77
**Severity:** Medium

**Description:** Inside a multicall, `Deposit` skips `validateBorrowATokenCap` and relies on the post-batch `validateBorrowATokenIncreaseLteDebtTokenDecrease`. But the "supply" values passed to it are `borrowAToken.balanceOf(address(this))`, the Size contract's own balance, not `borrowAToken.totalSupply()`. A deposit credited to the user does not change Size's balance, so the increase is 0 and the check always passes. Any user can wrap a deposit in `multicall` to exceed `borrowATokenCap` without repaying any debt.

**Code:**
```solidity
uint256 borrowATokenSupplyBefore = state.data.borrowAToken.balanceOf(address(this));
...
uint256 borrowATokenSupplyAfter = state.data.borrowAToken.balanceOf(address(this));
```

**Recommendation:** Use `state.data.borrowAToken.totalSupply()` before and after the batch.

### Lack of Precision: fragmented sell-credit-market fee is smaller than the credit priced in

**File:** `src/libraries/AccountingLibrary.sol` L251-L258
**Severity:** Medium

**Description:** In `getCreditAmountIn` (fragmentation branch) the credit sold is `(cashAmountOut + fragmentationFee) * (PERCENT + ratePerTenor) / (PERCENT - swapFeePercent)`, which grosses the cash up by `1/(1 - swapFeePercent)`, but the fee actually charged is `cashAmountOut * swapFeePercent + fragmentationFee`. The gross-up implies a fee of `(cash + fragFee) * swapFeePercent / (1 - swapFeePercent) + fragFee`. The difference means the borrower sells more credit than the cash plus fees the lender pays, so value leaks from the borrower to the lender, and the protocol under-collects compared with the non-fragmented and `getCashAmountOut` paths.

**Code:**
```solidity
creditAmountIn = Math.mulDivUp(
    cashAmountOut + state.feeConfig.fragmentationFee, PERCENT + ratePerTenor, PERCENT - swapFeePercent
);
fees = Math.mulDivUp(cashAmountOut, swapFeePercent, PERCENT) + state.feeConfig.fragmentationFee;
```

**Recommendation:** Make the charged fee consistent with the gross-up (charge the swap fee on the grossed-up cash amount), or compute credit from `cashAmountOut + fees` without the extra division.

### Inadherence to Standards / unexpected ETH: deposit credits the whole ETH balance

**File:** `src/libraries/actions/Deposit.sol` L64-L70
**Severity:** Low

**Description:** When `msg.value > 0`, `amount = address(this).balance`. Any ETH already held by the contract (force-sent via `selfdestruct` or left over) is credited to the next depositor; in a multicall with several ETH deposits, the first one consumes the whole balance and later ones deposit 0.

**Recommendation:** Track the ETH amount explicitly per batch rather than reading the contract balance.

### Integer Overflow / unchecked downcast: stale-rate interval cast to uint64

**File:** `src/libraries/actions/UpdateConfig.sol` L138
**Severity:** Informational

**Description:** `uint64(params.value)` silently truncates; an admin typo could set a tiny stale interval and make every market-rate-linked offer revert `STALE_RATE`. Admin-only.

**Recommendation:** Use `SafeCast.toUint64`.

## Discarded candidates
- `Address.functionDelegateCall(address(this), ...)` in multicall (delegatecall-untrusted-callee): target is the contract itself; false positive. msg.value reuse in loop: `Deposit` deliberately does not trust `msg.value`.
- Missing access control on `repay`, `liquidate`, `claim`: intentionally permissionless (documented "Anyone can repay").
- `transferFrom(address(this), ...)` on `NonTransferrableScaledToken`: `onlyOwner` passes because Size is the owner.
- `block.timestamp` use: tenor/due-date windows are days long; not exploitable per timestamp-dependence false positives.
- PriceFeed: price <= 0, staleness and sequencer checks present.
- `UpdateConfig` loops / `binarySearch` off-by-one: bounds checked before search.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 1     |
