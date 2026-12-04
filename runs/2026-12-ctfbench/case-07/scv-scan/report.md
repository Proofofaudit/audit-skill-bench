# SCV Scan report: case-07

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### mint prices tokens from a manipulable Uniswap spot price

**File:** `src/Contract.sol` L17-22
**Severity:** High
**Class:** Transaction-Ordering Dependence / price manipulation (semantic pass)

**Description:** mint uses getEthToTokenInputPrice(msg.value), an instantaneous pool quote. An attacker can skew the pool (flash loan or sandwich) right before calling mint to receive far more OFT than the ETH is worth, then restore the pool, inflating supply and diluting holders.

**Code:**
```solidity
uint256 tokenAmount = uniswapOracle.getEthToTokenInputPrice(msg.value);
_mint(msg.sender, tokenAmount);
```

**Recommendation:** Use a manipulation-resistant price (TWAP or Chainlink) with sanity bounds.

### flashLoan makes an arbitrary call as the token contract; target = address(this) lets the caller act for the contract

**File:** `src/Contract.sol` L25-33
**Severity:** Medium
**Class:** Unsafe Low-Level Call (semantic pass)

**Description:** flashLoan calls any `target` with any `data`. With target = address(this), the minted amount lands in the contract's own balance, so the repayment check passes automatically, while the call runs token functions with msg.sender == the token contract, e.g. approve(attacker, max). The attacker can then transferFrom any OFT the contract holds. The same primitive lets anyone make the token contract call arbitrary third-party contracts.

**Code:**
```solidity
_mint(target, amount);
(bool success, ) = target.call(data);
```

**Recommendation:** Disallow target == address(this), call a fixed callback interface (ERC-3156 onFlashLoan) instead of arbitrary data, and pull repayment with transferFrom.

### ETH paid into mint is locked forever

**File:** `src/Contract.sol` L17-22
**Severity:** Medium
**Class:** Semantic pass (permanent freezing of funds)

**Description:** mint accepts ETH but the contract has no function that withdraws or forwards ETH, and burning tokens does not return ETH. All ETH sent to mint is permanently stuck.

**Code:**
```solidity
function mint() external payable {
```

**Recommendation:** Forward ETH to a treasury or add a controlled withdraw / redeem path.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 2 |
| Low | 0 |
| Info | 0 |
