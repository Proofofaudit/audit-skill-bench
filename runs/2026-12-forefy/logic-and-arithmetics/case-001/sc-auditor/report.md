# Security Audit Report: forefy logic-and-arithmetics case-001 (LendingCore, PriceAccumulator)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (LendingCore.sol, PriceAccumulator.sol, interfaces/IOracle.sol)`.

Summary: 4 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 7.

## 1. Proved Findings

### [CRITICAL] PriceAccumulator.getPrice returns the sum of every spot sample ever recorded divided by 10, so the reported price grows without bound with each update  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/PriceAccumulator.sol` lines 48-61, `update, getPrice`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

update adds the current spot to _cumulativePrice once per block and never subtracts old samples or weights by time; getPrice returns _cumulativePrice / TWAP_WINDOW (10). After N updates the price is about N/10 times spot. update is permissionless, so anyone can call it each block. LendingCore uses getPrice for borrow, withdraw and liquidation, so collateral value inflates and borrowers can borrow far beyond their collateral (or, before 10 updates, the price is below spot and healthy users are liquidated).

**Impact:** Over-borrowing and wrongful liquidations; protocol insolvency.

**Exploit sketch:**

1. Call update() in 30 consecutive blocks
1. getPrice = 3e18 with spot 1e18
1. Deposit 10 collateral and borrow 22

Numeric example: Borrow 22 against collateral worth 10 (test_exploit_HS001).

**Remediation:** Implement a real TWAP: store (cumulative, timestamp) snapshots and divide the cumulative difference by elapsed time over the window.

### [CRITICAL] repay reduces debt without collecting any tokens, so any borrower can erase their debt for free and withdraw collateral  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/LendingCore.sol` lines 81-86, `repay`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

repay only decrements borrowedAmounts[msg.sender]; there is no transferFrom of the borrowed asset. A borrower can repay(type(uint256).max) at no cost and then withdraw all collateral. Debt bookkeeping is meaningless.

**Impact:** All loans can be cancelled without payment.

**Exploit sketch:**

1. deposit 10, borrow 7
1. repay(7) without paying
1. withdraw 10

Numeric example: test_exploit_HS003.

**Remediation:** Pull the repayment asset with transferFrom before decreasing debt.

### [HIGH] Spot price is derived from the oracle contract's own token balances, so a donation (or flash-loaned transfer) sets any price  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** oracle_randomness | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/PriceAccumulator.sol` lines 41-61, `_spotPrice, getPrice, update`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (0). Both sustained/escalated; proof passed

_spotPrice = wethBal * 1e18 / tokenBal using IERC20.balanceOf(address(this)). Anyone can transfer WETH (raise price) or collateral token (lower price) to the oracle. Before the first update getPrice returns this spot directly; after updates, the manipulated spot is accumulated permanently into _cumulativePrice. Combined with LendingCore this allows over-borrowing or forced liquidations.

**Impact:** Arbitrary price manipulation of the lending market.

**Exploit sketch:**

1. Eve donates 9000 WETH to the oracle
1. getPrice = 10e18
1. Eve borrows 75 against 10 collateral

Numeric example: test_exploit_HS002.

**Remediation:** Use a robust external oracle or an AMM TWAP, never raw balances.

### [HIGH] liquidate transfers the borrower's entire collateral to the caller without requiring any debt repayment  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/LendingCore.sol` lines 100-111, `liquidate`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

When debt exceeds 85% of collateral value, liquidate zeroes the debt and sends all collateral to msg.sender. The liquidator pays nothing, and the borrower loses collateral far exceeding the debt (e.g. 100 collateral for 75 debt). Combined with HS-001/HS-002 price manipulation, an attacker can make healthy positions liquidatable and seize them.

**Impact:** Borrowers lose all collateral; liquidators profit for free.

**Exploit sketch:**

1. Alice deposits 100, borrows 75
1. Price drops 12%
1. Eve liquidate(alice): receives 100 collateral, pays 0

Numeric example: test_exploit_HS004.

**Remediation:** Require the liquidator to repay debt and seize debt*(1+bonus)/price, capped by close factor.

## 2. Confirmed (Unproven)

### [MEDIUM] borrow records debt but never transfers any loan asset  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/LendingCore.sol` lines 71-79, `borrow`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

borrow increases borrowedAmounts and emits Borrowed but does not send tokens; there is no borrowable asset or liquidity in the contract. The lending market cannot deliver loans, while the debt can still trigger liquidation of the user's collateral.

**Impact:** Broken core function; users can be liquidated for debt they never received.

**Remediation:** Add a debt asset and transfer it on borrow.

### [LOW] healthFactor uses the 75% collateral factor instead of the 85% liquidation threshold  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/LendingCore.sol` lines 113-119, `healthFactor`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

healthFactor < 1e18 does not mean liquidatable (liquidation uses LIQUIDATION_BPS 8500), misleading users and bots.

**Impact:** Wrong off-chain risk signals.

**Remediation:** Use LIQUIDATION_BPS.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [HIGH] Price inflation via repeated update() then borrow/liquidate chain  (HS-007)

- **Status:** discarded | **Confidence:** Possible | **Category:** oracle_randomness | **Proof:** none
- **Location:** `src/PriceAccumulator.sol` lines 48-61, `update, getPrice`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Chain of HS-001/HS-002 with LendingCore.

**Dismissal reason:** No new root cause; same fixes as HS-001, HS-002 and HS-004. Clustered.

DA chain reasoning: ATTACK: Duplicate. VERIFY: Duplicate.

## Static Analysis Summary

Slither 0.11.2: Medium `divide-before-multiply` x5 in LendingCore (collateralValue then factor): minor precision loss, informational. Medium `incorrect-equality` x2 in PriceAccumulator (== 0 checks): benign. Low `missing-zero-check` x2: low. Low `reentrancy-benign`: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `LendingCore` (src/LendingCore.sol): Collateral deposits, debt bookkeeping against a 75% collateral factor, liquidation above 85% of collateral value, owner pause.
- `PriceAccumulator` (src/PriceAccumulator.sol): Price oracle from the contract's own token/WETH balances with a cumulative 'TWAP' updated once per block.

**Key invariants:**

- INV-001: getPrice approximates the true price over the TWAP window and is not manipulable in one transaction.
- INV-002: Debt only decreases when the borrower pays.
- INV-003: Liquidation seizes collateral proportional to repaid debt plus bonus.
- INV-004: borrowedAmounts <= collateralValue * CF.

**Trust assumptions:**

- owner honest
- borrowers/liquidators untrusted
- oracle balances can be changed by anyone via transfers; update() is permissionless

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | semantic_consistency | critical | getPrice divides an unbounded cumulative sum by a constant window |
| HS-002 | token_oracle_statefulness | critical | Spot price from raw balanceOf: donation/flash manipulation |
| HS-003 | accounting_entitlement | critical | repay reduces debt without transferring anything |
| HS-004 | economic_differential | high | liquidate seizes all collateral and requires no repayment |
| HS-005 | accounting_entitlement | medium | borrow never disburses any asset |
| HS-006 | semantic_consistency | low | healthFactor uses collateral factor instead of liquidation threshold |
| HS-007 | adversarial_deep | high | Price inflation via repeated update() + borrow/liquidate chain |
