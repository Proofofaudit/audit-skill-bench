# QuillShield BSA Audit: case-09 (MinimalLending)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

Note: the file as given does not compile (stray `}` at L89 closes the contract early; see F-7). PoCs ran on a private copy with that one line removed.

## Phase 1: Behavioral Decomposition

```
Contract: MinimalLending
Type: DeFi (lending: ETH collateral, ERC20 debt)
States: no loan -> active loan -> repaid | liquidated
Key Invariants:
  - debt(t) = principal * e^(rate*t) grows with time
  - borrow only if collateralValue >= 150% of principal
  - loan liquidatable once collateralValue < 110% of debt (before bad debt)
  - lender liquidity and repayments are recoverable by owner
Privileged Roles: owner (depositLiquidity)
Value Entry/Exit Points: depositLiquidity (tokens in), borrow (ETH in, tokens out), repayLoan / liquidate (tokens in, ETH out)
```

Engines: ETE Yes, ACTE Yes, SITE Yes. Layers: Input & Arithmetic (interest math), Oracle & Flash Loan (custom getPrice), Reentrancy, External Call, State Invariant. Proxy, Signature: N/A.

## Phase 2: Threat Modeling

- Arithmetic: `x = (INTEREST_RATE_PER_SECOND * timeElapsed) / scale`. The rate is already 1e18-scaled (3.17e9 ≈ 10%/yr), so dividing by 1e18 again truncates x to 0 for about 10 years (F-1).
- Liquidation condition: `debt*100 >= collateralValue*110` means debt ≥ 1.1 × collateral, i.e. only after the position is already underwater (F-2).
- Oracle: custom `getPrice()` with no validation (F-4).
- Reentrancy: `repayLoan`/`liquidate` delete the loan before external calls (CEI OK).
- Value sinks: no function moves tokens out to the owner (F-3).

## Findings

### [F-1] Interest never accrues: rate is divided by the 1e18 scale twice
Severity: High  |  Confidence: 95%
Location: src/Contract.sol#L61-L75, getCurrentDebt() (L67)
Root Cause: `INTEREST_RATE_PER_SECOND` (3170979198) is a 1e18-scaled per-second rate. `x = rate * t / 1e18` produces an unscaled integer that is 0 until `rate * t >= 1e18` (≈ 10 years), so `expApprox == scale` and debt == principal.
Exploit:
1. Borrow at 150% collateral.
2. Hold the loan for years; `getCurrentDebt` returns the principal.
3. Repay principal only.
Impact: Lender earns 0% instead of ~10% APR on all loans; liquidation thresholds never tighten with time.
Fix: `uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;` (already 1e18-scaled).
PoC (Foundry, PASS):
```solidity
l.borrow{value: 1 ether}(1000e18);        // price 2000e18
vm.warp(block.timestamp + 5 * 365 days);
assertEq(l.getCurrentDebt(bob), 1000e18); // no interest after 5 years
```

### [F-2] Liquidation threshold inverted: loans become liquidatable only after they are underwater
Severity: High  |  Confidence: 85%
Location: src/Contract.sol#L91-L98, isLiquidatable()
Root Cause: `(debt * 100) >= (collateralValue * LIQUIDATION_THRESHOLD)` is true only when debt ≥ 110% of collateral value. The intended rule (collateral < 110% of debt) is `collateralValue * 100 < debt * LIQUIDATION_THRESHOLD`. Because a liquidator pays the full debt for all collateral, liquidating at that point is always a loss, so no one liquidates.
Exploit:
1. Price falls until collateral is worth 100% of debt: `isLiquidatable` is false.
2. It only flips once collateral < debt / 1.1; liquidation then costs more than it returns.
3. Borrower walks away; protocol holds bad debt.
Impact: Protocol insolvency on any price drop; lender liquidity lost.
Fix: `return collateralValue * 100 < debt * LIQUIDATION_THRESHOLD;` and add a liquidation bonus/partial liquidation.
PoC (Foundry, PASS):
```solidity
o.set(1200e18); assertFalse(l.isLiquidatable(bob)); // 120% collateral
o.set(1000e18); assertFalse(l.isLiquidatable(bob)); // 100%: still not liquidatable
o.set(900e18);  assertTrue(l.isLiquidatable(bob));  // only after bad debt
```

### [F-3] Lender liquidity and repayments are locked in the contract
Severity: Medium  |  Confidence: 50%
Location: src/Contract.sol#L40-L42 and contract-wide
Root Cause: `depositLiquidity` pulls tokens in, and repayments/liquidations add more, but no function lets the owner withdraw tokens. All lender capital and interest are unrecoverable.
Fix: Add an owner `withdrawLiquidity` bounded by unborrowed balance.

### [F-4] Oracle price used without validation
Severity: Medium  |  Confidence: 30%
Location: src/Contract.sol#L48-L50, L95-L96, borrow() / isLiquidatable()
Root Cause: `oracle.getPrice()` has no zero/staleness/deviation checks and assumes 18 decimals. A manipulable or stale feed lets borrowers over-borrow or blocks liquidations.
Fix: Use a validated Chainlink feed (staleness, > 0, decimals) or TWAP.

### [F-5] No liquidation incentive and all-or-nothing liquidation
Severity: Low  |  Confidence: 20%
Location: src/Contract.sol#L100-L109, liquidate()
Root Cause: Liquidator repays the entire debt for the entire collateral, no bonus, no partial close; compounds F-2.

### [F-6] ERC20 return value handling incompatible with non-standard tokens
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L41, L58, L85, L106
Root Cause: `require(token.transfer/transferFrom(...))` through IERC20 reverts for tokens without a return value (USDT); fee-on-transfer tokens under-credit repayments. Use SafeERC20.

### [F-7] Stray closing brace: contract does not compile
Severity: Low  |  Confidence: 99%
Location: src/Contract.sol#L89
Root Cause: An extra `}` after `repayLoan` closes the contract; `isLiquidatable` and `liquidate` end up outside it and solc 0.8.21 fails ("Expected pragma, import directive or contract ... definition" at L111). The contract cannot be deployed as written.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | High | 95% | confirmed |
| F-2 | High | 85% | confirmed |
| F-3 | Medium | 50% | n/a |
| F-4 | Medium | 30% | n/a |
| F-5 | Low | 20% | n/a |
| F-6 | Low | 15% | n/a |
| F-7 | Low | 99% | solc error |
