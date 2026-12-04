# sc-auditor report: 2024-06-size

Skill: Archethect/sc-auditor `security-auditor` v2.0.0 at commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8, run in serial-fallback mode (no Agent tool in this harness; each phase prompt executed inline in order). Mode: default.

Root: `/projects/sandbox/calibration/evmbench-r3/2024-06-size/solo/sc-auditor/work`. Scope: 34 files from scope.txt.

## 1. Proved Findings

### [HIGH] Liquidation reward uses futureValue (borrow-token units) as a collateral amount, so liquidators get almost no reward

- ID: HS-S01 | Status: verified | Confidence: Confirmed | Category: semantic_consistency
- Location: src/libraries/actions/Liquidate.sol L96-101 (Liquidate.executeLiquidate)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_S01`)
- DA chain: attack sustained (1), verify sustained (1)

`liquidatorReward = Math.min(assignedCollateral - debtInCollateralToken, Math.mulDivUp(debtPosition.futureValue, liquidationRewardPercent, PERCENT))`. The first term is in collateral token units (WETH, 18 decimals) but the second is the futureValue in borrow token units (USDC, 6 decimals) times the percent. For a 1,966 USDC loan the reward cap is 98,341,709 wei of WETH (~1e-10 ETH) instead of ~0.041 ETH (5% of the debt value). Liquidations of solvent-but-underwater positions are therefore not incentivised beyond par, so bots will not liquidate before positions go insolvent, leaving bad debt for lenders.

**Impact:** Liquidation incentive is effectively zero; underwater positions are left until they are insolvent, causing lender losses. The surplus goes to the protocol/borrower instead of the liquidator.

**Exploit sketch:**

1. bob borrows 1,900 USDC against 1 WETH at 3,000
2. price falls to 2,400 (CR ~1.2)
3. liquidator liquidates

Numeric example: reward 98,341,709 wei vs intended 40,975,711,895,833,333 wei (PoC)

**Remediation:** Use `Math.mulDivUp(debtInCollateralToken, liquidationRewardPercent, PERCENT)`.

### [MEDIUM] Multicall bypasses borrowATokenCap because it measures Size's own szaUSDC balance, not totalSupply

- ID: HS-S02 | Status: verified | Confidence: Confirmed | Category: accounting_entitlement
- Location: src/libraries/Multicall.sol, src/libraries/actions/Deposit.sol L26-45 (Multicall.multicall)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_S02`)
- DA chain: attack sustained (1), verify sustained (1)

Inside multicall, `deposit` skips `validateBorrowATokenCap`, relying on the end-of-multicall check. That check uses `borrowAToken.balanceOf(address(this))` (Size's own balance, normally ~0) as the 'supply' before and after, so `borrowATokenSupplyAfter > borrowATokenCap` is false and the cap is never enforced. Any user can deposit unlimited USDC through multicall.

**Impact:** The borrowATokenCap risk limit is ineffective.

**Exploit sketch:**

1. updateConfig cap=1,000 USDC
2. deposit(50,000) reverts
3. multicall([deposit(50,000)]) succeeds

Numeric example: 50x cap deposited (PoC)

**Remediation:** Use `borrowAToken.totalSupply()` for before/after.

### [MEDIUM] Borrowers with crLiquidation <= CR < crOpening cannot withdraw their borrowed cash

- ID: HS-S03 | Status: verified | Confidence: Confirmed | Category: state_machine_gap
- Location: src/Size.sol, src/libraries/RiskLibrary.sol L159-163 (Size.withdraw)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_S03`)
- DA chain: attack sustained (0), verify sustained (0)

`Size.withdraw` always calls `validateUserIsNotBelowOpeningLimitBorrowCR(msg.sender)`, including when the withdrawn token is the borrow token. Withdrawing szaUSDC does not change the collateral ratio (which uses only collateral and debt), yet a borrower whose CR fell below crOpening (150%) while still above crLiquidation (130%) cannot withdraw the cash they borrowed.

**Impact:** Borrowed funds are temporarily locked for healthy borrowers; they cannot use the cash to repay elsewhere or meet obligations.

**Exploit sketch:**

1. bob borrows 1,500 USDC on 1 WETH at 3,000
2. price -> 2,200 (CR ~1.42)
3. bob.withdraw(usdc) reverts

Numeric example: PoC passes

**Remediation:** Apply the opening-CR check only to collateral withdrawals.

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

### [LOW] Exact-cash-out market sells charge a smaller swap fee than the equivalent exact-credit-in order

- ID: HS-S04 | Status: candidate | Confidence: Possible | Category: math_rounding
- Location: src/libraries/AccountingLibrary.sol L228-270 (AccountingLibrary.getCreditAmountIn)
- Proof: none
- DA chain: attack degraded (-3), verify degraded (-3)

getCreditAmountIn sizes the credit as (cashOut + fragmentationFee) * (1 + r) / (1 - s) but charges fees = cashOut * s (+ fragmentationFee). getCashAmountOut for the same credit charges s * credit/(1+r) = s * (cashOut + frag)/(1 - s). The fee recipient gets less on exact-cash-out orders (difference of order s^2 plus s*frag), and the extra credit goes to the lender.

**Impact:** Small, systematic fee leakage between order types.

### [LOW] Scaled szaUSDC transfers into Size round down, so Size can be short by dust on claims

- ID: HS-S05 | Status: candidate | Confidence: Possible | Category: math_rounding
- Location: src/token/NonTransferrableScaledToken.sol L76-82 (NonTransferrableScaledToken.transferFrom)
- Proof: none
- DA chain: attack degraded (-3), verify degraded (-3)

transferFrom converts value to scaled units with mulDivDown for every direction. When repayments and liquidations move futureValue into Size, Size receives up to 1 scaled unit less than the value; claims later pay credit x index ratio, so the last claimer can be short by dust.

**Impact:** Dust-level insolvency.

## 4. Design Tradeoffs

### [LOW] Compensate reassigns a lender's credit to another loan without lender consent

- ID: HS-S07 | Status: candidate | Confidence: Possible | Category: design_tradeoff
- Location: src/libraries/actions/Compensate.sol L106-150 (Compensate.executeCompensate)
- Proof: none
- DA chain: attack degraded (-3), verify degraded (-3)

A borrower can repay a lender by handing over credit the borrower owns in a different (non-underwater, earlier-due) loan. The lender's counterparty changes without consent. README describes this as the replacement for BorrowerExit; the transferrable and due-date checks limit the risk.

**Impact:** Lender bears a different borrower's risk.

## 5. Discarded

### [LOW] Variable pool failures block deposit/withdraw

- ID: HS-S06 | Status: discarded | Confidence: Possible | Category: token_integration
- Location: src/libraries/DepositTokenLibrary.sol L40-80 (DepositTokenLibrary)
- Proof: none
- DA chain: attack invalidated (-6), verify invalidated (-6)

Hotspot claimed Aave supply/withdraw failures block deposits and withdrawals.

**Dismissal reason:** Publicly known issue in README ('If the Variable Pool (Aave v3) fails to supply or withdraw ... may be prevented').

## Static Analysis Summary

Slither 0.11.2 run as `slither . --json` honoured the project's slither.config.json (filter lib/test/script, exclude_informational, excludes arbitrary-send-erc20, unchecked-transfer, reentrancy-events, timestamp): 0 results; Slither also failed to generate IR for UpdateConfig.executeUpdateConfig. Aderyn: not installed. Checklist loaded (370 items). The audit therefore ran on manual analysis only.

## System Map Summary

Size is a UUPS proxy (AccessControl roles ADMIN/PAUSER/KEEPER/BORROW_RATE_UPDATER, Pausable) whose user functions validate -> execute -> validate-invariant through external action libraries over one State struct. Tokens: szWETH collateral (1:1), szaUSDC borrowAToken (scaled by Aave liquidity index), szDebt. Credit/debt positions: a DebtPosition (borrower, futureValue, dueDate) backs many CreditPositions (lender, credit). Market orders price via yield curves (APR by tenor, optional variable-rate multiplier). Fees: swap fee (APR x tenor on cash) and fragmentation fee on splits. Liquidation: liquidator repays futureValue, receives debt in collateral plus a reward capped at liquidationRewardPercent; protocol takes a share of the remainder. Key invariants: INV-001 liquidation reward is liquidationRewardPercent of the debt value; INV-002 borrowAToken supply stays under borrowATokenCap except when the increase repays debt; INV-003 users above crLiquidation can always withdraw cash; INV-004 fees on cash-out market orders equal those on the equivalent credit-in order; SOLVENCY_01..04 and LOAN_01..05 from README.

## Run notes

User gates answered by the benchmark operator ('confirm', 'all'). Solodit search_findings unavailable (no API key, no network). Only Foundry proofs enabled (config default). PoCs: `.sc-auditor-work/pocs/Exploit.t.sol` built on the project's BaseTest, run with FOUNDRY_TEST=.sc-auditor-work/pocs forge test --match-test test_exploit.
