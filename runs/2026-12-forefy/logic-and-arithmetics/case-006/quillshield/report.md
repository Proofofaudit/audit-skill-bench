# QuillShield BSA Audit — logic-and-arithmetics case-006

Scope: `StableLending.sol`, `CollateralOracle.sol`, `interfaces/IStableLending.sol`
Layers used: oracle-flashloan, state-invariant, semantic-guard, input-arithmetic, reentrancy (guarded, CEI respected). Proxy, signature, DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: StableLending
Type: DeFi (CDP-style lending, ETH collateral) -> ETE Yes, ACTE Yes, SITE Yes
States: per user {no debt, healthy, liquidatable}
Key Invariants:
  - debt value <= collateral value * 100/150 (collateral valued by oracle price)
  - liquidation repays debt and gives collateral + bonus to the liquidator
  - totalDebt <= debtCeiling
Privileged Roles: owner (debt ceiling)
Value Entry/Exit Points: depositCollateral, repay (in); borrow, withdrawCollateral, liquidate (out)

Contract: CollateralOracle
Type: Oracle (admin-set, staleness check) -> ACTE Yes, SITE Lite
Privileged Roles: owner
```

## Oracle classification
`CollateralOracle.getPrice()` (admin push, 1h staleness): **never called by StableLending**. Collateral is valued 1:1 with debt.

## Findings

### [F-1] StableLending never uses the collateral oracle: collateral and debt are compared 1:1, so price moves never make positions liquidatable
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: StableLending.sol#L54-L93, borrow(), withdrawCollateral(), liquidate(), healthFactor(); CollateralOracle.sol#L36-L39
Root Cause: `maxBorrow = collateral * 100 / 150` uses raw wei with no `price`. The `CollateralOracle` with its staleness logic is deployed but not referenced.
Exploit: if the debt is meant to be in a stable unit (per the contract name and the oracle), a borrower's limit ignores the ETH price: after an ETH crash the position is under water in value terms but `liquidate` reverts `NotLiquidatable`; at a high price borrowers are under-lent.
Impact: Solvency checks do not reflect value; bad debt cannot be liquidated.
Fix: `maxBorrow = collateral * oracle.getPrice() / 1e18 * 100 / 150`, same in withdraw/liquidate/healthFactor.
PoC:
```solidity
lending.depositCollateral{value: 3 ether}(); lending.borrow(2 ether);
oracle.setPrice(price / 2);                    // collateral value halves
vm.expectRevert(StableLending.NotLiquidatable.selector); lending.liquidate(user);
```

### [F-2] `liquidate` gives the liquidator all collateral without repaying any debt
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.4, I=5, FP=0.5 -> Impact>=4 kept)
Location: StableLending.sol#L82-L93, liquidate()
Root Cause: The liquidator sends no ETH (function not payable); debt is wiped and `seized = collateral[user]` (100%). Today unreachable because of F-1 (no price, no interest), but once a price is wired in it is a free seizure of the whole position and leaves `totalDebt` liquidity unrecovered.
Fix: make it payable/pull `debt`, seize `debt * (1 + bonus) / price`, return the rest to the borrower.

### [F-3] No interest accrual: borrowing is free and positions can never deteriorate
Severity: Low  |  Confidence: 20%
Location: StableLending.sol#L54-L70
Root Cause: Debt is constant; borrowed ETH comes from other users' collateral with no compensation.
Fix: add a borrow rate paid to depositors.

### [F-4] Oracle owner can be set to zero; price is fully admin-controlled
Severity: Low  |  Confidence: 15%
Location: CollateralOracle.sol#L29-L44, setPrice(), transferOwnership()
Root Cause: No zero-address check; no deviation bounds on `setPrice`. A compromised key sets any price (relevant once F-1 is fixed).
Fix: zero check, two-step ownership, deviation caps or a decentralised feed.

### [F-5] `setDebtCeiling` can be set below `totalDebt`, blocking all borrows
Severity: Info  |  Confidence: 10%
Location: StableLending.sol#L106-L109

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Oracle unused, collateral valued 1:1 | High |
| F-2 | Free full-collateral liquidation | Medium |
| F-3 | No interest | Low |
| F-4 | Oracle admin control / zero owner | Low |
| F-5 | Ceiling below totalDebt | Info |

PoC written for High finding, not executed (see run.md).
