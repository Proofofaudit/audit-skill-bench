# scv-scan report: logic-and-arithmetics case-013

Scope: `src/CapitalPool.sol`, `src/LoanReceiver.sol`, `src/interfaces/IFlashLoan.sol` (pragma ^0.8.0).

### Flash loan repayment check subtracts the principal: borrowers keep the loan

**File:** `CapitalPool.sol` L77-L95
**Severity:** Critical

**Description:** After the callback, the pool requires `balance >= balanceBefore - amount + fee`. That only demands the fee back, not the principal. A borrower takes `maxLoanAmount`, returns only `fee`, and keeps `amount - fee`. Repeated loans drain the pool.

**Code:**
```solidity
require(
    token.balanceOf(address(this)) >= balanceBefore - amount + fee,
    "repayment insufficient"
);
```

**Recommendation:** `require(token.balanceOf(address(this)) >= balanceBefore + fee)`.

### Deposits give no claim: only the owner can withdraw

**File:** `CapitalPool.sol` L58-L66
**Severity:** High

**Description:** `deposit` is open to anyone, but it records no balance or shares, and `withdraw` is `onlyOwner` and sends to `owner`. Every third-party deposit (and every flash-loan fee earned on it) can only be withdrawn by the owner.

**Recommendation:** Track depositor shares and let depositors withdraw their share plus fees, or restrict `deposit` to the owner.

### Lack of Precision: fee rounds to zero for small loans

**File:** `CapitalPool.sol` L73-L75, L82
**Severity:** Low

**Description:** `amount * 30 / 10000` is 0 for `amount < 334`, so small loans are free and the fee always rounds down.

**Recommendation:** Round the fee up.

### Unchecked ERC20 return values

**File:** `CapitalPool.sol` L84; `LoanReceiver.sol` L158, L166
**Severity:** Low

**Description:** The `transfer` of the loan and of the repayment ignore the return value. The balance check catches a failed repayment, but a failed loan transfer that returns `false` still runs the callback, and the receiver continues without the funds.

**Recommendation:** Use `SafeERC20`.

## Discarded candidates

- Reentrancy into `deposit` during the callback (deposits count toward repayment): `nonReentrant` is shared across `deposit` and `flashLoan`.
- `LoanReceiver.onFlashLoan` initiator check: the pool only calls `msg.sender` back, so a third party cannot trigger a callback on the receiver.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 1     |
| Medium   | 0     |
| Low      | 2     |
| Info     | 0     |
