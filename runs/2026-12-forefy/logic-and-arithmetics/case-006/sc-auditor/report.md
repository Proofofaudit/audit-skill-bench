# Security Audit Report: forefy logic-and-arithmetics case-006 (StableLending, CollateralOracle)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (StableLending.sol, CollateralOracle.sol, interfaces/IStableLending.sol)`.

Summary: 2 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 2 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] StableLending ignores CollateralOracle: collateral is valued 1:1 against debt, so price moves never affect borrow limits or liquidations  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** oracle_randomness | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/StableLending.sol` lines 54-104, `borrow, withdrawCollateral, liquidate, healthFactor, maxBorrowable`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; proof passed

All collateral math uses collateral[user] * 100 / COLLATERAL_FACTOR in raw wei; CollateralOracle.getPrice (with its staleness check) is never called. For a stable-denominated debt this means a fall in the collateral price leaves positions 'healthy' forever, and bad debt cannot be liquidated; a rise does not let users borrow more.

**Impact:** Protocol accumulates bad debt with no liquidation; oracle safety checks are dead code.

**Exploit sketch:**

1. Alice deposits 150 ETH, borrows 100
1. Oracle price -90%
1. liquidate(alice) reverts NotLiquidatable

Numeric example: healthFactor stays 1e18 after the crash (test_exploit_HS001).

**Remediation:** Value collateral as collateral * oracle.getPrice() / priceDecimals in borrow, withdraw, liquidate and views.

### [MEDIUM] Liquidation can never trigger: the liquidation threshold equals the borrow limit and debt never grows  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/StableLending.sol` lines 54-93, `borrow, withdrawCollateral, liquidate`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

borrow and withdrawCollateral enforce debt <= collateral*100/150, and liquidate requires debt > collateral*100/150. With no price input and no interest accrual, no state transition can make debt exceed the limit, so liquidate is dead code.

**Impact:** No liquidation mechanism.

**Exploit sketch:**

1. borrow at max
1. 10 years pass
1. liquidate reverts

Numeric example: test_exploit_HS002.

**Remediation:** Price collateral, add a liquidation threshold above the borrow LTV and accrue interest.

## 2. Confirmed (Unproven)

### [HIGH] liquidate gives the caller the borrower's entire collateral while clearing the debt, with no repayment from the liquidator  (HS-003)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** economic_differential | **Proof:** none
- **Location:** `src/StableLending.sol` lines 82-93, `liquidate`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

liquidate is not payable and takes no repayment: it zeroes debt, subtracts it from totalDebt and sends all collateral to msg.sender. The borrowed ETH is never returned to the pool, so the pool loses the debt amount and the borrower loses collateral exceeding the debt. Once HS-001 is fixed (or interest added), any liquidatable position becomes a free payout to the first caller.

**Impact:** Pool loses principal on every liquidation; borrowers lose all collateral.

**Remediation:** Require msg.value covering debt (or a close factor) and seize debt*(1+bonus) of collateral.

### [LOW] CollateralOracle.transferOwnership accepts address(0) and is single-step  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/CollateralOracle.sol` lines 41-44, `transferOwnership`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Transferring to zero or a mistyped address permanently disables setPrice; after one hour getPrice reverts StalePrice for every consumer.

**Impact:** Permanent oracle outage after a mistake.

**Remediation:** Zero check and two-step transfer.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Borrowed ETH is paid out of other users' collateral  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/StableLending.sol` lines 54-80, `borrow, withdrawCollateral`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

There is no separate lending liquidity; borrow pays from the shared balance that holds everyone's collateral.

**Dismissal reason:** Each borrower's debt is backed by 150% of its own collateral and repay restores the balance; non-borrowers can always withdraw as total collateral minus debt <= balance. No insolvency without HS-001/HS-003.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

### [LOW] Reentrancy through ETH calls  (HS-005)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/StableLending.sol` lines 54-93, `borrow, withdrawCollateral, liquidate`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

ETH sent with call.

**Dismissal reason:** nonReentrant on all state-changing functions; state updated before the call.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `arbitrary-send-eth` in liquidate (sends seized collateral to msg.sender): the free-seizure design is HS-003. Low `missing-zero-check` transferOwnership: confirmed (HS-004). Low `timestamp`: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `StableLending` (src/StableLending.sol): ETH collateral, ETH-denominated debt at a 150% collateral ratio, debt ceiling, full liquidation when debt exceeds collateral/1.5.
- `CollateralOracle` (src/CollateralOracle.sol): Owner-set collateral price with 1 hour staleness check.

**Key invariants:**

- INV-001: Collateral is valued with the oracle price when computing borrow limits and liquidations.
- INV-002: Undercollateralized positions can be liquidated.
- INV-003: Liquidators repay debt in exchange for collateral plus a bounded bonus.
- INV-004: Oracle ownership cannot be lost.

**Trust assumptions:**

- oracle owner and lending owner honest
- borrowers/liquidators untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | token_oracle_statefulness | high | CollateralOracle never used: collateral valued 1:1 with debt |
| HS-002 | state_machine | medium | Liquidation unreachable: same ratio for borrow and liquidation, no interest, no price |
| HS-003 | economic_differential | high | liquidate seizes all collateral and requires no repayment |
| HS-004 | semantic_consistency | low | Oracle transferOwnership to zero bricks price updates and lending (stale) |
| HS-005 | callback_liveness | low | ETH call in borrow/withdraw/liquidate |
| HS-006 | accounting_entitlement | medium | Borrowed ETH comes from other users' collateral (no separate liquidity) |
