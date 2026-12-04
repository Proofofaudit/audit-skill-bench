# Auditmos Security Audit — case-07

Skills triggered (by code patterns: Uniswap price getter, payable mint, flash loan with arbitrary `target.call(data)`): **audit-oracle**, **audit-reentrancy**, **audit-state-validation**, **audit-slippage**.

> I'm using the **audit-oracle** skill to analyze this contract for price manipulation and oracle dependency vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...
> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-slippage** skill to analyze this contract for slippage/MEV vulnerabilities...

---

# Oracle Security Audit Report

**Contract:** OracleFlashToken
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 0

---

## [CRITICAL] Mint price is a manipulable Uniswap spot quote, and the contract offers free unlimited flash mints to manipulate it
**Pattern:** #9 (spot price instead of TWAP)
**File:** `src/Contract.sol`
**Lines:** 17-22, 25-33
**Function:** `mint()`, `flashLoan()`

### Description
`mint()` prices tokens with `getEthToTokenInputPrice(msg.value)`, the instantaneous output of a Uniswap V1 pool. That quote moves with the pool reserves, so it can be pushed in one transaction. `flashLoan()` mints any `amount` of OFT for free with no fee and no cap. An attacker flash-mints OFT, dumps it into the OFT/ETH pool (raising the pool's token reserve so ETH buys many more OFT), calls `mint()` at the inflated rate, buys back OFT cheaply to repay, and keeps the excess OFT.

### Vulnerable Code
```solidity
19: uint256 tokenAmount = uniswapOracle.getEthToTokenInputPrice(msg.value);
21: _mint(msg.sender, tokenAmount);
...
27: _mint(target, amount);          // free, uncapped flash mint
28: (bool success, ) = target.call(data);
```

### Price Manipulation Analysis
- Pool reserves: X ETH, Y OFT. Quote for e ETH is about `e*Y/(X+e)`.
- Selling F flash-minted OFT gives reserves (X - dx, Y + F); the quote rises with Y + F and falls with X.
- With F much larger than Y, the mint quote approaches the whole inflated token reserve per ETH sent.
- The attacker repays F and keeps the extra minted supply, diluting every holder.

### Proof of Concept
```solidity
function onFlash() external {               // target = attacker contract
    token.approve(address(pool), type(uint256).max);
    pool.tokenToEthSwapInput(F, 1, block.timestamp);         // dump flash-minted OFT
    token.mint{value: 1 ether}();                             // mint at inflated quote
    pool.ethToTokenSwapInput{value: address(this).balance}(1, block.timestamp); // buy back
    token.transfer(address(token), F);                        // repay flash mint
}
function testExploit() public {
    token.flashLoan(F, address(this), abi.encodeCall(this.onFlash, ()));
    assertGt(token.balanceOf(address(this)), fairMintAmount * 10);
}
```

### Remediation
Use a manipulation-resistant price (Chainlink, or a Uniswap V2/V3 TWAP over a sufficient window), cap/charge a fee on flash mints, and block `mint()` while a flash loan is active.

---

# State Validation Audit Report

**Contract:** OracleFlashToken
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 2 | Low: 0

## [MEDIUM] Arbitrary call from the token contract: `target = address(this)` grants the attacker allowance over the contract's own OFT
**Pattern:** #6 (missing access control on critical call)
**File:** `src/Contract.sol`
**Lines:** 25-33
**Function:** `flashLoan()`

### Description
`target` and `data` are fully attacker-chosen and the call is made from the token contract. With `target = address(this)` and `data = approve(attacker, max)`, the contract approves the attacker as spender of its own balance. The minted `amount` lands on the contract itself, so the repayment check passes and the amount is burned. The attacker can then `transferFrom` any OFT ever held by the contract. The same primitive lets the contract call any external contract as `msg.sender`.

### Vulnerable Code
```solidity
28: (bool success, ) = target.call(data);
```

### Impact
- **Attack Vector:** Direct, permissionless.
- **Impact Severity:** Theft of OFT sent to the contract; contract identity usable as a caller.

### Proof of Concept
```solidity
token.flashLoan(1, address(token), abi.encodeCall(IERC20.approve, (attacker, type(uint256).max)));
assertEq(token.allowance(address(token), attacker), type(uint256).max);
token.transferFrom(address(token), attacker, token.balanceOf(address(token)));
```

### Remediation
Use the ERC-3156 pattern: call a fixed `onFlashLoan` callback on `msg.sender`/receiver, disallow `target == address(this)`, and pull repayment with `transferFrom`.

**Gas Impact:** negligible.

## [MEDIUM] ETH paid into `mint()` is locked forever
**Pattern:** #3 (missing path for state)
**File:** `src/Contract.sol`
**Lines:** 17-22
**Function:** `mint()`

### Description
ETH sent to `mint()` stays in the contract. There is no withdraw, redeem or owner sweep, so all ETH is stuck permanently.

### Vulnerable Code
```solidity
17: function mint() external payable {
```

### Impact
- **Funds at Risk:** 100% of ETH paid for mints.

### Proof of Concept
After any `mint{value: 1 ether}()`, `address(token).balance == 1 ether` with no function able to move it.

### Remediation
Add a redeem function or a controlled treasury withdrawal.

**Gas Impact:** n/a.

---

# Reentrancy Audit Report

**Contract:** OracleFlashToken
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `flashLoan` has no `nonReentrant`. Nested flash loans were traced: each inner call measures its own `balanceBefore` and burns its own `amount`, and the outer check still requires the outer repayment, so no net mint arises from reentry alone. Reentry into `mint()` during the callback is the manipulation path reported under the oracle finding. No separate finding.

---

# Slippage Audit Report

**Contract:** OracleFlashToken
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

`mint()` has no `minTokensOut`; a sandwich can lower the user's mint amount. This is the same root cause as the oracle finding (spot quote) and is not reported separately.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Spot-price mint plus free flash mints - unlimited cheap minting.

### Checklist verification
- TWAP usage (oracle): **violated**.
- Oracle revert handling: a reverting oracle blocks `mint` only; no finding.
- Access control on critical calls: **violated** (arbitrary call).
- Fund paths: ETH has no exit (Medium).
- CEI / nonReentrant: traced, no separate finding.
