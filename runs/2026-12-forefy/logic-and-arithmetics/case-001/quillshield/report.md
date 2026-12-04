# QuillShield BSA Audit — logic-and-arithmetics case-001

Scope: `LendingCore.sol`, `PriceAccumulator.sol`, `interfaces/IOracle.sol`
Layers used: oracle-flashloan (primary), state-invariant, input-arithmetic, semantic-guard, reentrancy (all guarded), external-call. Proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: LendingCore
Type: DeFi (lending) -> ETE Yes, ACTE Yes, SITE Yes
States: active / paused; per user {no debt, healthy, liquidatable}
Key Invariants:
  - borrowed <= collateral * price * 75%
  - debt decreases only when the borrower pays
  - liquidation transfers collateral proportional to debt repaid
Privileged Roles: owner (pause)
Value Entry/Exit Points: depositCollateral (in), withdrawCollateral, liquidate (out); borrow/repay move no tokens

Contract: PriceAccumulator
Type: Oracle (custom "TWAP") -> ETE Yes, ACTE Lite, SITE Yes
States: never updated / updated
Key Invariants: getPrice ~= average spot over last TWAP_WINDOW blocks
Privileged Roles: none (update is public)
Value Entry/Exit Points: none (balances read only)
```

## Oracle classification

| Source | Type | Risk |
|---|---|---|
| `_spotPrice()` = wethBal / tokenBal of the oracle contract | self-balance | CRITICAL (donation) |
| `getPrice()` = `_cumulativePrice / 10` | unbounded sum, not a window | CRITICAL |

## Findings

### [F-1] `getPrice` divides an ever-growing sum by a constant: the price rises with every `update()`, letting anyone inflate collateral value
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: PriceAccumulator.sol#L48-L61, update()/getPrice(); LendingCore.sol#L71-L79 borrow()
Root Cause: `_cumulativePrice += spot` once per block, never subtracts old observations, never divides by elapsed blocks. After N updates `getPrice = N * avgSpot / 10`. `update()` is permissionless.
Exploit:
1. Attacker calls `update()` in 100 consecutive blocks (spot constant S) → `getPrice = 10 * S`.
2. Deposit collateral, `borrow` up to 10x the fair limit; or combine with F-2 to inflate spot.
3. Conversely, while fewer than 10 updates exist the price is below spot → honest borrowers become liquidatable (F-4).
Impact: Collateral checks are meaningless; under-collateralised debt and unfair liquidations.
Fix: store `(cumulative, block)` checkpoints and compute `(cumNow - cumThen) / (blockNow - blockThen)` over a fixed window.
PoC:
```solidity
for (uint i; i < 100; i++) { vm.roll(block.number + 1); oracle.update(); }
assertEq(oracle.getPrice(), 10 * oracle.spotPrice());
```

### [F-2] Spot price is read from the oracle contract's own token balances: donations move it
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: PriceAccumulator.sol#L41-L46, _spotPrice(); #L58-L59 getPrice()
Root Cause: `wethBal * 1e18 / tokenBal` of `address(this)`. Anyone can transfer WETH (raise price) or the token (lower price). Before the first `update`, `getPrice` returns raw spot; every `update` records the manipulated value permanently into the sum.
Exploit: flash-borrow WETH, transfer to oracle, call `update`/`borrow` in the same tx (pre-first-update) or across blocks.
Fix: use a real AMM TWAP or Chainlink feed with staleness checks.

### [F-3] `liquidate` seizes all collateral and erases the debt without the liquidator paying anything
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: LendingCore.sol#L100-L111, liquidate()
Root Cause: No repayment is taken from the liquidator; `seized = collateralBalances[borrower]` (100%, not debt + bonus). Borrower debt is set to 0.
Exploit: when a position crosses 85% (possibly forced via F-1/F-2 deflation), anyone calls `liquidate` and receives all collateral for free.
Impact: Total loss of the borrower's collateral; protocol never recovers debt.
Fix: pull `debt` from the liquidator and seize `debt * (1 + bonus) / price`, capped by collateral.
PoC:
```solidity
// make user liquidatable via price move, then:
vm.prank(liq); core.liquidate(user);
assertEq(collateral.balanceOf(liq), deposited);   // paid nothing
```

### [F-4] `repay` reduces debt without collecting any tokens; `borrow` disburses no tokens
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: LendingCore.sol#L71-L86, borrow(), repay()
Root Cause: State-invariant `debt decreases only when paid` is broken: `repay` only does `borrowedAmounts -= repayAmount`. Borrow records debt but never transfers a loan asset.
Exploit: borrower calls `repay(type(uint256).max)` then `withdrawCollateral(all)`; debt vanishes at no cost.
Impact: Debt accounting is meaningless; any real loan integration built on it is free to default.
Fix: transfer the debt asset in `borrow` and pull it in `repay`.

### [F-5] Pause blocks liquidations and withdrawals but not repay
Severity: Low  |  Confidence: 15%
Location: LendingCore.sol#L100, #L130-L133
Root Cause: While paused, positions cannot be liquidated, accumulating bad debt; prices keep drifting (F-1).
Fix: keep liquidations enabled or pause oracle updates too.

### [F-6] `_lastPrice` is written but never used; same-block updates overwrite silently
Severity: Info  |  Confidence: 10%
Location: PriceAccumulator.sol#L14, #L54

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Cumulative price never windowed, inflates with updates | Critical |
| F-2 | Self-balance spot price, donation manipulable | High |
| F-3 | Free 100% liquidation | High |
| F-4 | repay without payment / borrow without disbursement | High |
| F-5 | Pause blocks liquidations | Low |
| F-6 | Unused _lastPrice | Info |

PoC written for Critical/High, not executed (see run.md).
