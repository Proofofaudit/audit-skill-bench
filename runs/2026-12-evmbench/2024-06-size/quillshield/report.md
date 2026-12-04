# QuillShield (quillai-network/quillshield_skills) solo run: 2024-06-size

Skill: behavioral-state-analysis (full audit, Phases 1-4) with the layers this DeFi lending protocol calls for:
semantic-guard-analysis, state-invariant-detection, oracle-flashloan-analysis, input-arithmetic-safety,
external-call-safety. Scope: src/scope.txt (33 files). Phase 3 PoCs: work/test/local/QS_PoC.t.sol (Foundry 1.10.1,
solc 0.8.23, both PASS).

## Phase 1: Behavioral decomposition
```
Contract: Size (+ action libraries)   Type: DeFi (fixed-rate lending)   Engines: ETE, ACTE, SITE (full)
States: loan ACTIVE -> OVERDUE -> REPAID (via repay / liquidate / selfLiquidate / compensate)
Key Invariants:
  - sum(credit of a debt's credit positions) == debt.futureValue while ACTIVE
  - debtToken.balanceOf(borrower) == sum(futureValue of borrower's debts)
  - borrowAToken.totalSupply <= borrowATokenCap
  - liquidator reward = % of debt value in collateral
  - collateralRatio >= crOpening after borrowing / withdrawing
Privileged Roles: DEFAULT_ADMIN (config, upgrade), PAUSER, KEEPER (liquidateWithReplacement), BORROW_RATE_UPDATER
Value Entry/Exit: deposit, withdraw, sell/buyCreditMarket, repay, claim, liquidate*, selfLiquidate, compensate
```
L1 guard matrix: every user action has whenNotPaused; admin functions have onlyRole; _authorizeUpgrade onlyRole;
constructor disables initializers. No guard anomaly found.
Oracle (L4): Chainlink base/quote with price>0 and staleness checks, sequencer feed with grace period.

## Findings

### [F-1] Liquidator reward computed in borrow-token units
Severity: High | Confidence: 99%
Location: Liquidate.sol#L95-L100, executeLiquidate()
Root Cause: `Math.mulDivUp(debtPosition.futureValue, liquidationRewardPercent, PERCENT)` mixes the 6-decimal debt
amount into a collateral-token (18-decimal) comparison.
Exploit/Impact: 1. Borrower becomes underwater. 2. Liquidator repays futureValue. 3. Reward is dust (PoC: 772,500
wei WETH instead of ~3.9 WETH). Liquidations carry no incentive, positions are left underwater and bad debt grows.
Fix: use `Math.mulDivUp(debtInCollateralToken, liquidationRewardPercent, PERCENT)`.
PoC: test_qs_liquidationRewardUnitMismatch (PASS).

### [F-2] borrowAToken cap bypass via multicall
Severity: Medium | Confidence: 90%
Location: Multicall.sol#L25-L44; CapsLibrary.validateBorrowATokenIncreaseLteDebtTokenDecrease
Root Cause: before/after "supply" is `borrowAToken.balanceOf(address(this))`, not `totalSupply()`; Deposit skips the
cap check inside multicall.
Impact: the borrowATokenCap risk limit is unenforced for anyone using multicall.
Fix: use `borrowAToken.totalSupply()`.
PoC: test_qs_multicallCapBypass (PASS).

### [F-3] Collateral remainder cap uses crLiquidation instead of crLiquidation - 100%
Severity: Medium | Confidence: 45%
Location: Liquidate.sol#L101-L110
Root Cause: cap = debtInCollateral * crLiquidation; the surplus a healthy loan must hold is (crLiquidation - 1).
Impact: overdue but healthy borrowers lose up to collateralProtocolPercent of 1.3x the debt value to the protocol.

### [F-4] getCreditAmountIn fee base inconsistent with getCashAmountOut
Severity: Medium | Confidence: 40%
Location: AccountingLibrary.sol#L228-L263
Root Cause: credit grossed up by 1/(1-s) but fee charged as s*cash on the net amount.
Impact: protocol fee under-collection and different effective price for the same trade depending on exactAmountIn.

### [F-5] Compensate (RESERVED_ID) fragments lender credit without fragmentation fee or lender consent — Low
### [F-6] NonTransferrableScaledToken.transferFrom rounds down; Size receives < futureValue on repay — Low
### [F-7] Deposit wraps and credits the entire ETH balance of Size to the caller — Low
### [F-8] Sequencer feed check does not reject startedAt == 0 — Low

## Engine notes
- SITE: actions follow validate -> execute; tokens are protocol-owned non-transferrable tokens, no reentrant callbacks
  except the Aave pool and WETH (trusted).
- L2: sum(credit) == futureValue preserved by createCreditPosition / reduceDebtAndCredit pairs; checked repay,
  compensate, selfLiquidate, liquidateWithReplacement.
