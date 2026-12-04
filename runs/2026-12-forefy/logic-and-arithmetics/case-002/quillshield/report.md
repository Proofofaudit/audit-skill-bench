# QuillShield BSA Audit — logic-and-arithmetics case-002

Scope: `LendingPool.sol`, `InterestRateModel.sol`, `interfaces/ILendingPool.sol`
Layers used: input-arithmetic (primary), state-invariant, semantic-guard, reentrancy (guarded), external-call. Oracle, proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: LendingPool
Type: DeFi (ETH lending pool) -> ETE Yes, ACTE Yes, SITE Yes
States: active / paused
Key Invariants:
  - borrower debt = borrowShares * borrowIndex / 1e18
  - totalBorrows == Σ debts
  - borrows require collateral
  - depositors can withdraw deposits + interest
Privileged Roles: owner (pause)
Value Entry/Exit Points: deposit, repay (in); withdraw, borrow (out)

Contract: InterestRateModel
Type: Utility (rate math) -> ETE No, ACTE Lite, SITE Lite
```

## Arithmetic analysis

| Expression | Location | Issue |
|---|---|---|
| `shares = amount / borrowIndex` | L90 | missing `* 1e18`, rounds to whole ETH |
| `owed = shares * borrowIndex` | L100 | missing `/ 1e18`, inconsistent with L113 |
| `borrowRate * util / SCALE * (SCALE - rf) / SCALE` | IRM L37 | division before multiplication |

## Findings

### [F-1] `borrow` has no collateral or deposit requirement: anyone can borrow the whole pool
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: LendingPool.sol#L87-L96, borrow()
Root Cause: The only check is pool liquidity. No collateral, no relation to `depositBalances`.
Exploit: 1. Attacker calls `borrow(address(pool).balance)`. 2. Receives all deposited ETH and never repays.
Impact: Loss of all depositor funds.
Fix: require collateral (or limit to a share of the caller's deposit) with a health check.
PoC:
```solidity
vm.deal(alice, 100 ether); vm.prank(alice); pool.deposit{value: 100 ether}();
vm.prank(att); pool.borrow(100 ether);
assertEq(att.balance, 100 ether);
```

### [F-2] Borrow shares computed as `amount / borrowIndex`: debts below 1 ETH round to zero shares
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: LendingPool.sol#L90, borrow(); #L100 repay(); #L113 getBorrowBalance()
Root Cause: Index is 1e18-scaled, so shares should be `amount * 1e18 / borrowIndex`. With `borrowIndex >= 1e18`, `borrow(1e18 - 1)` mints 0 shares, and `borrow(1.99e18)` mints 1 share whose `owed = 1 * borrowIndex ≈ 1e18`. Even with collateral (F-1 fixed) debts are under-recorded up to ~1 ETH per call.
Exploit: loop `borrow(0.999 ether)`; each call records 0 shares, so nothing is ever owed.
Impact: Free ETH; `totalBorrows` drifts above real debt (amount added, owed subtracted), inflating `utilizationRate` permanently.
Fix: `shares = amount * 1e18 / borrowIndex` (round up), `owed = shares * borrowIndex / 1e18` (round up).

### [F-3] Debt unit mismatch between `repay` and `getBorrowBalance`
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=3, FP=0.5)
Location: LendingPool.sol#L100, #L113
Root Cause: `repay` uses `shares * borrowIndex`; the view divides by 1e18. Once F-2 is fixed (18-dec shares), `repay` would demand 1e18x the debt; as written the view shows 1e-18 of the real debt, so integrators/UIs under-report.
Fix: one consistent formula with `/ 1e18`.

### [F-4] Depositors earn no interest; borrower interest is not distributed
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: LendingPool.sol#L57-L85, accrueInterest(), withdraw()
Root Cause: `depositBalances` are nominal; interest only inflates `totalBorrows`. Repaid interest stays in the contract with no owner.
Fix: use deposit shares tied to `cash + totalBorrows`.

### [F-5] Withdrawals fail when ETH is lent out; no liquidation path
Severity: Low  |  Confidence: 20%
Location: LendingPool.sol#L79, withdraw()
Root Cause: No liquidation or rate response (the InterestRateModel is unused, fixed `INTEREST_RATE_PER_BLOCK`), so high utilization locks depositors indefinitely.
Fix: integrate the rate model and liquidations.

### [F-6] InterestRateModel: division before multiplication and unbounded `reserveFactor`
Severity: Low  |  Confidence: 15%
Location: InterestRateModel.sol#L27-L38, getSupplyRate(); #L13 getBorrowRate()
Root Cause: `borrowRate * util / SCALE * (SCALE - rf) / SCALE` truncates twice; `reserveFactor > 1e18` underflows; `getBorrowRate` is not `view` (emits), so view callers cannot use it.
Fix: `borrowRate * util * (SCALE - rf) / (SCALE * SCALE)`; bound rf.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Uncollateralised borrow | Critical |
| F-2 | Share math rounds debt to zero | Critical |
| F-3 | Debt unit mismatch | Medium |
| F-4 | No interest for depositors | Medium |
| F-5 | Illiquidity, no liquidation / rate model unused | Low |
| F-6 | IRM precision / bounds | Low |

PoC written for Critical findings, not executed (see run.md).
