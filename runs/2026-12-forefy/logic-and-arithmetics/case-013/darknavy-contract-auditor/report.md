# 🔐 contract-auditor — case-013

`CapitalPool.sol` · `LoanReceiver.sol` · `interfaces/IFlashLoan.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Flash Loan Repayment Check Ignores Principal |
| 2 | Medium | Deposits Are Not Recorded And Cannot Be Withdrawn By Depositors |
| 3 | Low | Flash Fee Rounds To Zero For Small Loans |
| 4 | Low | Unchecked Token Transfer Return Values |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| CapitalPool.sol | 6 / 6 | DFS by Agent 1 (flash loan pool) |
| LoanReceiver.sol | 3 / 3 | DFS by Agent 1 (example borrower) |

---

## [Critical] 1. Flash Loan Repayment Check Ignores Principal

> `CapitalPool.flashLoan(maxLoanAmount, data)`
>   → `token.transfer(borrower, amount)` → `Borrower.onFlashLoan()` returns only `fee`
>     → `balanceOf(this) >= balanceBefore - amount + fee` → **passes; borrower keeps the principal**

`CapitalPool.flashLoan` · guard: **nonReentrant, whitelist (if enabled)**

**Precondition** — any borrower contract (whitelist disabled by default); loan up to `maxLoanAmount`

**Impact** — the pool is drained in `balance / maxLoanAmount` transactions; each costs the attacker only the 0.3% fee

**Description** — the post-callback check (L87-90) requires the balance to be at least `balanceBefore - amount + fee` instead of `balanceBefore + fee`, so returning just the fee satisfies it.

**Assumptions** — none.

```diff
-            token.balanceOf(address(this)) >= balanceBefore - amount + fee,
+            token.balanceOf(address(this)) >= balanceBefore + fee,
```

---

## [Medium] 2. Deposits Are Not Recorded And Cannot Be Withdrawn By Depositors

> `CapitalPool.deposit(amount)` → no balance credited
>   → `withdraw(amount)` → `onlyOwner` → **only owner can remove any funds**

`CapitalPool.deposit` · guard: **none**

**Precondition** — any third party deposits

**Impact** — depositors lose their tokens to the owner and earn no share of `totalFeesCollected`

**Description** — `deposit` (L58-61) records nothing per depositor, and `withdraw` (L63-66) is owner-only and sends to the owner.

**Assumptions** — assumes third parties are meant to supply liquidity, as the public `deposit` suggests.

```diff
+    mapping(address => uint256) public shares; // mint on deposit, burn on withdraw, fees accrue to shares
```

---

## [Low] 3. Flash Fee Rounds To Zero For Small Loans

> `CapitalPool.flashLoan(333, data)`
>   → `fee = 333 * 30 / 10000 = 0` → **free loan**

`CapitalPool.flashLoan` · guard: **none**

**Precondition** — loans below 334 base units

**Impact** — fee-free borrowing of dust amounts; material only for low-decimal tokens

**Description** — the fee rounds down (L82) with no minimum.

---

## [Low] 4. Unchecked Token Transfer Return Values

> `CapitalPool.flashLoan()` → `token.transfer(msg.sender, amount)` / `LoanReceiver.onFlashLoan()` → `transfer(pool, repay)`
>   → **false return ignored**

`CapitalPool.flashLoan` · guard: **none**

**Precondition** — token returns `false` instead of reverting

**Impact** — a failed loan transfer still runs the callback; LoanReceiver's repayment and `rescue` failures go unnoticed

**Description** — return values at CapitalPool L84 and LoanReceiver L42, L50 are ignored.
