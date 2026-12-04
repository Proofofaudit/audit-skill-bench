# Auditmos Security Skills Audit: autonomous-audit/case-001

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-reentrancy`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, math-precision (only sums), oracle, signature, slippage, staking
**Files Analyzed:** `BatchTransfer.sol`, `OperatorRegistry.sol`, `interfaces/IBatchTransfer.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 2 | Low: 5

---

# State Validation Audit Report

**Contract:** BatchTransfer, OperatorRegistry, IBatchTransfer
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 2 | Low: 5

## [HIGH] Finding #1: batchSend authorises operators by tx.origin, so any contract an operator calls can drain the vault
**Pattern:** #6 - Missing Access Control
**File:** `BatchTransfer.sol`
**Lines:** 71-84
**Function:** `batchSend()`

### Description
batchSend checks `operators[tx.origin]` instead of `msg.sender`. Any contract that an operator EOA interacts with (a phishing dApp, a malicious token callback, an airdrop claim) can call batchSend in the same transaction and send the whole primary-token balance to attacker addresses. batchSendToken uses msg.sender correctly, so the check is inconsistent.

### Vulnerable Code
```solidity
71:     function batchSend(address[] calldata recipients, uint256[] calldata amounts) external {
72:         require(operators[tx.origin], "not operator");
73:         if (recipients.length != amounts.length) revert LengthMismatch();
74:         uint256 total;
75:         for (uint256 i = 0; i < amounts.length; i++) {
76:             total += amounts[i];
77:         }
78:         uint256 limit = spendingLimit[address(token)];
79:         if (limit > 0 && total > limit) revert SpendingLimitExceeded(total, limit);
80:         for (uint256 i = 0; i < recipients.length; i++) {
81:             token.transfer(recipients[i], amounts[i]);
82:         }
83:         emit BatchSent(address(token), recipients.length, total);
84:     }
```

### Impact
- **Attack Vector:** Indirect, an operator is lured into calling any attacker contract
- **Impact Severity:** Unauthorized fund transfer
- **Funds at Risk:** entire `token` balance of BatchTransfer (bounded only by spendingLimit per call, and the attacker can call repeatedly in one tx)

### Proof of Concept
```solidity
contract Phish { function claim(BatchTransfer bt, IERC20 t) external {
  address[] memory r = new address[](1); r[0] = address(this);
  uint256[] memory a = new uint256[](1); a[0] = t.balanceOf(address(bt));
  bt.batchSend(r, a); // tx.origin == operator, passes
}}
// vm.prank(operator, operator); phish.claim(bt, token); assertEq(token.balanceOf(address(phish)), vaultBalance);
```

### Remediation
Use `if (!operators[msg.sender]) revert NotOperator();` as in batchSendToken.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: ERC20 transfer/transferFrom return values ignored
**Pattern:** #4 - Unchecked Return Values
**File:** `BatchTransfer.sol`
**Lines:** 81,102,108
**Function:** `batchSend(), batchSendToken(), deposit(), withdraw()`

### Description
Every token call ignores the boolean return value. With tokens that return false instead of reverting, a batch emits BatchSent with the full total although recipients got nothing, and deposit emits Deposited although nothing was pulled. Tokens that return no value (USDT) make these calls revert because the interface expects a bool.

### Vulnerable Code
```solidity
81:             token.transfer(recipients[i], amounts[i]);
// ...
102:             t.transfer(recipients[i], amounts[i]);
// ...
108:         token.transferFrom(msg.sender, address(this), amount);
```

### Impact
- **Attack Vector:** Indirect, depends on token behaviour
- **Impact Severity:** silent failure, incorrect off-chain accounting from events; USDT-like tokens unusable

### Proof of Concept
```solidity
// token returns false on insufficient balance
bt.batchSendToken(address(falseToken), recipients, amounts); // no revert
assertEq(falseToken.balanceOf(recipients[0]), 0); // but BatchSent emitted
```

### Remediation
Use OpenZeppelin SafeERC20 `safeTransfer`/`safeTransferFrom`.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Re-registering a deregistered operator pushes a duplicate into _operatorList
**Pattern:** #1/5 - state consistency on re-registration
**File:** `OperatorRegistry.sol`
**Lines:** 34-41,53-71
**Function:** `register(), operatorCount(), getOperators()`

### Description
deregister only sets registeredOperators[op]=false and leaves the address in _operatorList. register only checks the mapping, so a deregister/register cycle pushes the same address again. operatorCount then counts it twice and getOperators returns duplicates; the list also grows without bound, making both views more expensive.

### Vulnerable Code
```solidity
34:     function register(address operator) external onlyAdmin {
35:         if (operator == address(0)) revert ZeroAddress();
36:         if (registeredOperators[operator]) revert AlreadyRegistered();
37:         registeredOperators[operator] = true;
38:         operatorSince[operator] = block.timestamp;
39:         _operatorList.push(operator);
40:         emit OperatorRegistered(operator, block.timestamp);
41:     }
// ...
53:     function operatorCount() external view returns (uint256 count) {
54:         for (uint256 i = 0; i < _operatorList.length; i++) {
55:             if (registeredOperators[_operatorList[i]]) count++;
56:         }
57:     }
58: 
59:     function getOperators() external view returns (address[] memory active) {
60:         uint256 count;
61:         for (uint256 i = 0; i < _operatorList.length; i++) {
62:             if (registeredOperators[_operatorList[i]]) count++;
63:         }
64:         active = new address[](count);
65:         uint256 idx;
66:         for (uint256 i = 0; i < _operatorList.length; i++) {
67:             if (registeredOperators[_operatorList[i]]) {
68:                 active[idx++] = _operatorList[i];
69:             }
70:         }
```

### Impact
- **Impact Severity:** state corruption of the operator set; inflated operatorCount for any consumer relying on it

### Proof of Concept
```solidity
reg.register(a); reg.deregister(a); reg.register(a);
assertEq(reg.operatorCount(), 2); // only one operator
```

### Remediation
Track an index per operator and swap-and-pop on deregister, or skip the push when the address is already in the list.

**Gas Impact:** negligible

## [LOW] Finding #4: batchSend ignores supportedTokens, so removing the primary token has no effect
**Pattern:** #3 - Unexpected Empty Inputs / validation bypass
**File:** `BatchTransfer.sol`
**Lines:** 61-64,71-84
**Function:** `batchSend()`

### Description
removeSupportedToken(token) is meant to stop sends of a token, but batchSend never checks supportedTokens[address(token)], so operators can keep sending the primary token after the owner removed it.

### Vulnerable Code
```solidity
61:     function removeSupportedToken(address _token) external onlyOwner {
62:         supportedTokens[_token] = false;
63:         emit TokenRemoved(_token);
64:     }
// ...
71:     function batchSend(address[] calldata recipients, uint256[] calldata amounts) external {
72:         require(operators[tx.origin], "not operator");
73:         if (recipients.length != amounts.length) revert LengthMismatch();
74:         uint256 total;
75:         for (uint256 i = 0; i < amounts.length; i++) {
76:             total += amounts[i];
77:         }
78:         uint256 limit = spendingLimit[address(token)];
79:         if (limit > 0 && total > limit) revert SpendingLimitExceeded(total, limit);
80:         for (uint256 i = 0; i < recipients.length; i++) {
81:             token.transfer(recipients[i], amounts[i]);
82:         }
83:         emit BatchSent(address(token), recipients.length, total);
84:     }
```

### Impact
- **Attack Vector:** Direct, by an operator
- **Impact Severity:** owner's token kill switch bypassed

### Proof of Concept
```solidity
bt.removeSupportedToken(address(token));
vm.prank(op, op); bt.batchSend(r, a); // still succeeds
```

### Remediation
Add `if (!supportedTokens[address(token)]) revert TokenNotSupported();` to batchSend.

**Gas Impact:** negligible

## [LOW] Finding #5: Spending limit is per call only, operators can bypass it with repeated batches
**Pattern:** #6 - Missing Access Control (limit design)
**File:** `BatchTransfer.sol`
**Lines:** 78-79,98-99
**Function:** `batchSend(), batchSendToken()`

### Description
spendingLimit caps the total of one batch, but there is no per-period or cumulative cap, so an operator (or the tx.origin phisher of finding #1) can split any amount into several calls. A limit of 0 also means unlimited.

### Vulnerable Code
```solidity
78:         uint256 limit = spendingLimit[address(token)];
79:         if (limit > 0 && total > limit) revert SpendingLimitExceeded(total, limit);
// ...
98:         uint256 limit = spendingLimit[_token];
99:         if (limit > 0 && total > limit) revert SpendingLimitExceeded(total, limit);
```

### Impact
- **Impact Severity:** spending limit gives no real protection against a compromised operator

### Proof of Concept
```solidity
for (uint i; i < 10; i++) { vm.prank(op); bt.batchSendToken(tok, r, aAtLimit); } // 10x the limit
```

### Remediation
Track cumulative spend per period (e.g. per day) and treat 0 as 'disabled' explicitly.

**Gas Impact:** negligible

## [LOW] Finding #6: Single-step admin transfer in OperatorRegistry
**Pattern:** #1 - Ownership transfer
**File:** `OperatorRegistry.sol`
**Lines:** 28-32
**Function:** `transferAdmin()`

### Description
transferAdmin sets the new admin in one step. A mistyped non-zero address loses admin control permanently. The zero address is rejected, so this is Low per the skill's admin rule.

### Vulnerable Code
```solidity
28:     function transferAdmin(address newAdmin) external onlyAdmin {
29:         if (newAdmin == address(0)) revert ZeroAddress();
30:         emit AdminTransferred(admin, newAdmin);
31:         admin = newAdmin;
32:     }
```

### Impact
- **Impact Severity:** admin lock-out on a typo

### Proof of Concept
```solidity
reg.transferAdmin(address(0xdead)); // registry admin lost
```

### Remediation
Use a pending admin plus acceptAdmin (Ownable2Step pattern).

**Gas Impact:** negligible

## [LOW] Finding #7: OperatorRegistry is not used by BatchTransfer, so deregistration does not revoke batch rights
**Pattern:** #6 - Missing Access Control (integration)
**File:** `BatchTransfer.sol`
**Lines:** 13,44-53
**Function:** `addOperator(), batchSend()`

### Description
BatchTransfer keeps its own operators mapping and never queries OperatorRegistry.isAuthorized. Deregistering an operator in the registry leaves it able to call batchSend/batchSendToken.

### Vulnerable Code
```solidity
13:     mapping(address => bool) public operators;
// ...
44:     function addOperator(address op) external onlyOwner {
45:         if (op == address(0)) revert ZeroAddress();
46:         operators[op] = true;
47:         emit OperatorAdded(op);
48:     }
49: 
50:     function removeOperator(address op) external onlyOwner {
51:         operators[op] = false;
52:         emit OperatorRemoved(op);
53:     }
```

### Impact
- **Impact Severity:** stale operator authorisation if the registry is treated as the source of truth

### Proof of Concept
```solidity
reg.deregister(op); vm.prank(op); bt.batchSendToken(tok, r, a); // still allowed
```

### Remediation
Check `registry.isAuthorized(msg.sender)` in BatchTransfer or remove the duplicate registry.

**Gas Impact:** negligible

## [LOW] Finding #8: Owner can only withdraw the primary token; other supported tokens have no withdraw path
**Pattern:** #4 - Funds handling
**File:** `BatchTransfer.sol`
**Lines:** 107-115
**Function:** `withdraw()`

### Description
deposit and withdraw work only for `token`. Balances of other supported tokens can leave the contract only through operator batches, so the owner cannot recover them directly.

### Vulnerable Code
```solidity
107:     function deposit(uint256 amount) external onlyOwner {
108:         token.transferFrom(msg.sender, address(this), amount);
109:         emit Deposited(address(token), amount);
110:     }
111: 
112:     function withdraw(uint256 amount) external onlyOwner {
113:         token.transfer(owner, amount);
114:         emit Withdrawn(address(token), amount);
115:     }
```

### Impact
- **Impact Severity:** tokens stuck unless an operator sends them

### Proof of Concept
```solidity
otherToken.transfer(address(bt), 100); // no owner function withdraws otherToken
```

### Remediation
Add `withdrawToken(address t, uint256 amount) onlyOwner`.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A | no 2-step process |
| 2 | Functions validate array lengths > 0 before processing | PASS | empty arrays are a no-op |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | removed primary token still sendable via batchSend (#3) |
| 4 | Return values from all function calls are checked | FAIL | ERC20 return values ignored (#2) |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A | no IDs |
| 7 | Array parameters have matching length validation | PASS | LengthMismatch checks |
| 8 | Access control modifiers on all administrative functions | FAIL | batchSend authorises tx.origin (#1) |
| 9 | State variables updated before external calls (CEI pattern) | PASS | no state written after transfers |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A | no pause |
| 11 | Grace periods implemented after unpause events | N/A | no pause |

---

# Reentrancy Security Audit Report

**Contract:** BatchTransfer, OperatorRegistry, IBatchTransfer
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | no state after calls |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | N/A | no nonReentrant, no exploitable state |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS |  |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS |  |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] batchSend authorises operators by tx.origin, so any contract an operator calls can drain the vault (BatchTransfer.sol:71-84)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | batchSend authorises operators by tx.origin, so any contract an operator calls can drain the vault | BatchTransfer.sol:71-84 |
| 2 | Medium | audit-state-validation | ERC20 transfer/transferFrom return values ignored | BatchTransfer.sol:81,102,108 |
| 3 | Medium | audit-state-validation | Re-registering a deregistered operator pushes a duplicate into _operatorList | OperatorRegistry.sol:34-41,53-71 |
| 4 | Low | audit-state-validation | batchSend ignores supportedTokens, so removing the primary token has no effect | BatchTransfer.sol:61-64,71-84 |
| 5 | Low | audit-state-validation | Spending limit is per call only, operators can bypass it with repeated batches | BatchTransfer.sol:78-79,98-99 |
| 6 | Low | audit-state-validation | Single-step admin transfer in OperatorRegistry | OperatorRegistry.sol:28-32 |
| 7 | Low | audit-state-validation | OperatorRegistry is not used by BatchTransfer, so deregistration does not revoke batch rights | BatchTransfer.sol:13,44-53 |
| 8 | Low | audit-state-validation | Owner can only withdraw the primary token; other supported tokens have no withdraw path | BatchTransfer.sol:107-115 |
