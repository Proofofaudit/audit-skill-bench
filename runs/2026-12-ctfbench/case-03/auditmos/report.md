# Auditmos Security Audit — case-03

Skills triggered (by code patterns: loop over user-growable array, ERC20 `transfer` return values, division of balance): **audit-state-validation**, **audit-liquidation-dos** (unbounded-loop / reverting-transfer DoS patterns), **audit-math-precision**, **audit-reentrancy**.

> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-liquidation-dos** skill to analyze this contract for denial-of-service vulnerabilities in its distribution loop...
> I'm using the **audit-math-precision** skill to analyze this contract for arithmetic and precision vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...

---

# DoS Audit Report

**Contract:** Airdrop
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

---

## [HIGH] Unbounded participant loop and all-or-nothing transfers can lock the whole airdrop
**Pattern:** #1 (many small positions / unbounded loop), #12 (token deny-list reverts)
**File:** `src/Contract.sol`
**Lines:** 27-33, 36-50
**Function:** `distribute()`, `register()`

### Description
`register()` is permissionless for any eligible address and appends to `participants` with no cap. `distribute()` pays everyone in one transaction, so enough registrations push it past the block gas limit. A single failing transfer (blocklisted recipient for USDC/USDT-style tokens, or a token that returns no bool) also reverts the whole loop. There is no batching and no recovery path, so the tokens stay locked forever.

### Vulnerable Code
```solidity
47: for (uint256 i = 0; i < totalParticipants; i++) {
48:     require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
49: }
```

### Impact
- **Attack Vector:** Direct - an attacker with many eligible addresses (or one blocklisted address) registers before the deadline.
- **Impact Severity:** Permanent DoS of distribution; all airdrop tokens locked.
- **Funds at Risk:** 100% of the contract's token balance.

### Proof of Concept
```solidity
function testDistributeOOG() public {
    for (uint i; i < 20_000; i++) { vm.prank(address(uint160(i + 1000))); airdrop.register(); } // eligible mock returns true
    vm.warp(deadline + 1);
    vm.expectRevert();                   // out of gas at 30M block gas limit
    airdrop.distribute{gas: 30_000_000}();
}
```

### Remediation
Use a pull pattern: compute the per-user share once after the deadline and let each participant `claim()`; skip or escrow failed transfers; use SafeERC20.

**Gas Impact:** moves cost to claimers; removes unbounded loop.

---

## [MEDIUM] `require(token.transfer(...))` breaks with tokens that return no value
**Pattern:** #4 (unchecked/incompatible return values - state-validation) / #11-#12 class
**File:** `src/Contract.sol`
**Lines:** 48
**Function:** `distribute()`

### Description
Tokens such as USDT do not return a bool from `transfer`. The call through `IERC20` reverts on decode, so `distribute()` can never succeed for such tokens.

### Vulnerable Code
```solidity
48: require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
```

### Impact
- **Attack Vector:** Configuration - any non-standard token.
- **Impact Severity:** DoS; tokens locked.

### Proof of Concept
Deploy with a USDT-like mock whose `transfer` returns nothing; `distribute()` reverts.

### Remediation
`using SafeERC20 for IERC20; token.safeTransfer(...)`.

**Gas Impact:** negligible.

---

# Mathematical Precision Audit Report

**Contract:** Airdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Division remainder and late deposits are locked forever
**Pattern:** #2 (rounding down)
**File:** `src/Contract.sol`
**Lines:** 42-45
**Function:** `distribute()`

### Description
`balance / totalParticipants` rounds down and the remainder stays in the contract. Tokens sent after `distributed = true` also stay. There is no sweep function.

### Vulnerable Code
```solidity
43: uint256 amountPerParticipant = balance / totalParticipants;
45: distributed = true;
```

### Impact
- **Loss Magnitude:** up to `totalParticipants - 1` token units, plus any late deposit.

### Proof of Concept
Balance 10, 3 participants: each gets 3, 1 unit is stuck forever.

### Remediation
Send the remainder to the last participant or add an owner sweep after distribution.

**Gas Impact:** negligible.

---

# State Validation Audit Report

**Contract:** Airdrop
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Constructor auto-registers the deployer and depends on eligibility at deploy time
**Pattern:** #3 (unexpected inputs)
**File:** `src/Contract.sol`
**Lines:** 20-25
**Function:** `constructor`

### Description
The constructor calls `register()`, so the deployer is always a participant and deployment reverts if the deployer is not eligible or if `_registrationDeadline` is already in the past. The deployer receives an airdrop share whether or not that is intended.

### Vulnerable Code
```solidity
24: register();
```

### Impact
- **Impact Severity:** deployer takes a share; deployment fails with some configurations.

### Proof of Concept
Deploy with an `IEligible` that returns false for the deployer: constructor reverts "Not eligible".

### Remediation
Remove the call or make it explicit and documented.

**Gas Impact:** none.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Unbounded loop / single reverting transfer locks the entire airdrop.

### Checklist verification
- Unbounded loops (liquidation-dos): **violated** (`participants`).
- Deny-list / reverting transfers: **violated**.
- Return values (state-validation): checked, but incompatible with no-return tokens.
- Rounding (math-precision): remainder locked (Low).
- Reentrancy: `distributed = true` set before the loop (CEI holds); no findings.
- Access control: `distribute` is intentionally permissionless; no admin functions.
