# Auditmos Security Skills Audit: autonomous-audit/case-009

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-signature`, `audit-reentrancy`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, math-precision (only counters), oracle, slippage, staking
**Files Analyzed:** `MultiSigWallet.sol`, `SignatureValidator.sol`, `interfaces/IMultiSig.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-signature** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 1 | Low: 4

---

# State Validation Audit Report

**Contract:** MultiSigWallet, SignatureValidator, IMultiSig
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 3

## [HIGH] Finding #1: Approvals of removed owners keep counting toward the threshold
**Pattern:** #5 - state corruption via stale counters
**File:** `MultiSigWallet.sol`
**Lines:** 90-99,109-121
**Function:** `execute(), removeOwner()`

### Description
approvalCount is a plain counter and removeOwner does not touch approvals. When an owner is removed (e.g. because the key is compromised), every pending transaction they approved still has their vote in approvalCount, and execute only compares approvalCount with threshold. The removed owner also can no longer revoke, because revoke is onlyOwner. A transaction can thus execute with fewer than `threshold` current owners agreeing.

### Vulnerable Code
```solidity
90:     function execute(uint256 txId) external onlyOwner {
91:         Transaction storage t = transactions[txId];
92:         if (t.executed) revert AlreadyExecuted();
93:         if (t.approvalCount < threshold) revert BelowThreshold();
94:         t.executed = true;
95:         nonce++;
96:         (bool ok,) = t.to.call{value: t.value}(t.data);
97:         if (!ok) revert ExecutionFailed();
98:         emit Executed(txId);
99:     }
// ...
109:     function removeOwner(address owner) external onlySelf {
110:         if (!isOwner[owner]) revert NotOwner();
111:         require(owners.length - 1 >= threshold, "would break threshold");
112:         isOwner[owner] = false;
113:         for (uint256 i = 0; i < owners.length; i++) {
114:             if (owners[i] == owner) {
115:                 owners[i] = owners[owners.length - 1];
116:                 owners.pop();
117:                 break;
118:             }
119:         }
120:         emit OwnerRemoved(owner);
121:     }
```

### Impact
- **Attack Vector:** compromised or removed owner's earlier approvals plus fewer current owners
- **Impact Severity:** threshold bypass, unauthorised execution of wallet transactions
- **Funds at Risk:** wallet balance and any asset it controls

### Proof of Concept
```solidity
// owners A,B,C threshold 2. Malicious tx T submitted by C, approved by C.
// Owners remove C (via self-call). Now only A,B are owners, T.approvalCount == 1.
// If A approves T (or B is tricked), T executes with 1 current-owner approval + C's stale vote.
// Also: lower threshold to 1 after removal -> T executes with zero current-owner approvals.
```

### Remediation
Count approvals at execution time by iterating current owners (`for owners: if approved[txId][o] count++`), or clear the removed owner's approvals.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: Re-added owners inherit their old approvals, and removed owners cannot revoke
**Pattern:** #1 - multi-step state validation
**File:** `MultiSigWallet.sol`
**Lines:** 82-88,101-107
**Function:** `revoke(), addOwner()`

### Description
approved[txId][owner] is never cleared. An owner who is removed and later re-added still has approvals on old pending transactions, and while removed they cannot revoke them. Pending transactions that the current owners consider dead can become executable again.

### Vulnerable Code
```solidity
82:     function revoke(uint256 txId) external onlyOwner {
83:         if (transactions[txId].executed) revert AlreadyExecuted();
84:         if (!approved[txId][msg.sender]) revert NotApproved();
85:         approved[txId][msg.sender] = false;
86:         transactions[txId].approvalCount -= 1;
87:         emit Revoked(txId, msg.sender);
88:     }
// ...
101:     function addOwner(address owner) external onlySelf {
102:         if (owner == address(0)) revert ZeroAddress();
103:         if (isOwner[owner]) revert DuplicateOwner();
104:         isOwner[owner] = true;
105:         owners.push(owner);
106:         emit OwnerAdded(owner);
107:     }
```

### Impact
- **Impact Severity:** stale approvals revive old transactions

### Proof of Concept
```solidity
approve(T) by C; removeOwner(C); addOwner(C); // C's approval on T still counted, C never re-approved
```

### Remediation
Version owners (owner epoch) or clear approvals on removal.

**Gas Impact:** negligible

## [LOW] Finding #3: Pending transactions cannot be cancelled or expire
**Pattern:** #8 - no cancellation
**File:** `MultiSigWallet.sol`
**Lines:** 67-99
**Function:** `submit(), execute()`

### Description
Transactions have no expiry and no cancel path. Once approvals reach the threshold, any owner can execute it at any later time, even after circumstances changed, unless approvers individually revoke.

### Vulnerable Code
```solidity
67:     function submit(address to, uint256 value, bytes calldata data) external onlyOwner returns (uint256 txId) {
68:         txId = transactions.length;
69:         transactions.push(Transaction(to, value, data, false, 0));
70:         emit Submitted(txId);
71:     }
72: 
73:     function approve(uint256 txId) external onlyOwner {
74:         if (txId >= transactions.length) revert InvalidTransaction();
75:         if (transactions[txId].executed) revert AlreadyExecuted();
76:         if (approved[txId][msg.sender]) revert AlreadyApproved();
77:         approved[txId][msg.sender] = true;
78:         transactions[txId].approvalCount += 1;
79:         emit Approved(txId, msg.sender);
80:     }
81: 
82:     function revoke(uint256 txId) external onlyOwner {
83:         if (transactions[txId].executed) revert AlreadyExecuted();
84:         if (!approved[txId][msg.sender]) revert NotApproved();
```

### Impact
- **Impact Severity:** stale approved transactions remain a standing risk

### Proof of Concept
```solidity
// T approved by 2/3 in January, executed by any owner in December
```

### Remediation
Add an expiry or a cancel() executed through the wallet.

**Gas Impact:** negligible

## [LOW] Finding #4: revoke and execute do not check txId bounds
**Pattern:** #5 - Non-Existent ID
**File:** `MultiSigWallet.sol`
**Lines:** 82-93
**Function:** `revoke(), execute()`

### Description
Unlike approve, revoke and execute index transactions[txId] without a bounds check and revert with an array-out-of-bounds panic instead of InvalidTransaction.

### Vulnerable Code
```solidity
82:     function revoke(uint256 txId) external onlyOwner {
83:         if (transactions[txId].executed) revert AlreadyExecuted();
84:         if (!approved[txId][msg.sender]) revert NotApproved();
85:         approved[txId][msg.sender] = false;
86:         transactions[txId].approvalCount -= 1;
87:         emit Revoked(txId, msg.sender);
88:     }
89: 
90:     function execute(uint256 txId) external onlyOwner {
91:         Transaction storage t = transactions[txId];
92:         if (t.executed) revert AlreadyExecuted();
93:         if (t.approvalCount < threshold) revert BelowThreshold();
```

### Impact
- **Impact Severity:** poor error handling only

### Proof of Concept
```solidity
vm.expectRevert(stdError.indexOOBError); wallet.execute(999);
```

### Remediation
Add `if (txId >= transactions.length) revert InvalidTransaction();`.

**Gas Impact:** negligible

## [LOW] Finding #5: nonce is incremented but never used
**Pattern:** #6 - unused state
**File:** `MultiSigWallet.sol`
**Lines:** 23,95
**Function:** `execute()`

### Description
nonce suggests replay protection for signed approvals, but nothing reads it and SignatureValidator is unused, so off-chain tooling may assume signature-based approvals exist.

### Vulnerable Code
```solidity
23:     uint256 public nonce;
// ...
95:         nonce++;
```

### Impact
- **Impact Severity:** none on-chain; misleading

### Proof of Concept
```solidity
// no function consumes nonce
```

### Remediation
Remove it or implement signature approvals that include it.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | execute trusts approvalCount from owners who were later removed (#1) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | PASS | zero/duplicate owners rejected |
| 4 | Return values from all function calls are checked | PASS | call result checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | removeOwner leaves approvals and counts inconsistent (#1, #2) |
| 6 | ID existence is verified before use | FAIL | revoke/execute/getTransaction do not check txId bounds (#4) |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | owner management onlySelf |
| 9 | State variables updated before external calls (CEI pattern) | PASS | executed set before call |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Signature Security Audit Report

**Contract:** MultiSigWallet, SignatureValidator, IMultiSig
**Skill:** `audit-signature`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #6: SignatureValidator.splitSignature has no s-range or v checks
**Pattern:** #6 - Signature Malleability
**File:** `SignatureValidator.sol`
**Lines:** 35-42
**Function:** `splitSignature()`

### Description
splitSignature returns raw (v, r, s) without enforcing low-s or v in {27, 28}. If a caller passes them to ecrecover, malleable signatures and address(0) results are accepted. The wallet does not use the library today, so Low.

### Vulnerable Code
```solidity
35:     function splitSignature(bytes memory sig) internal pure returns (uint8 v, bytes32 r, bytes32 s) {
36:         require(sig.length == 65, "invalid sig length");
37:         assembly {
38:             r := mload(add(sig, 32))
39:             s := mload(add(sig, 64))
40:             v := byte(0, mload(add(sig, 96)))
41:         }
42:     }
```

### Impact
- **Impact Severity:** latent malleability for future integrations

### Proof of Concept
```solidity
(v,r,s) = splitSignature(sig); ecrecover(h, v ^ 1, r, n - s) == signer // malleated sig accepted
```

### Remediation
Use OpenZeppelin ECDSA.tryRecover, which enforces both.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All signatures include and verify nonces | N/A | library not used by the wallet |
| 2 | Nonces properly incremented after signature consumption | N/A |  |
| 3 | chain_id is included in EIP-712 domain separator | N/A |  |
| 4 | All relevant parameters are included in signed messages | N/A |  |
| 5 | Signatures have expiration timestamps (deadline) | N/A |  |
| 6 | Deadline validation implemented (block.timestamp <= deadline) | N/A |  |
| 7 | ecrecover() return values are checked for address(0) | PASS | OZ recover reverts on address(0) |
| 8 | Using OpenZeppelin's ECDSA library to prevent malleability | FAIL | splitSignature has no s/v checks (#5) |
| 9 | Signature verification happens before state changes (CEI pattern) | N/A |  |
| 10 | No signature reuse possible after revocation/state change | N/A |  |

---

# Reentrancy Security Audit Report

**Contract:** MultiSigWallet, SignatureValidator, IMultiSig
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | executed and nonce set before call |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | N/A |  |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS |  |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS | re-entry into execute blocked by executed flag |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Approvals of removed owners keep counting toward the threshold (MultiSigWallet.sol:90-99,109-121)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | Approvals of removed owners keep counting toward the threshold | MultiSigWallet.sol:90-99,109-121 |
| 2 | Medium | audit-state-validation | Re-added owners inherit their old approvals, and removed owners cannot revoke | MultiSigWallet.sol:82-88,101-107 |
| 3 | Low | audit-state-validation | Pending transactions cannot be cancelled or expire | MultiSigWallet.sol:67-99 |
| 4 | Low | audit-state-validation | revoke and execute do not check txId bounds | MultiSigWallet.sol:82-93 |
| 5 | Low | audit-state-validation | nonce is incremented but never used | MultiSigWallet.sol:23,95 |
| 6 | Low | audit-signature | SignatureValidator.splitSignature has no s-range or v checks | SignatureValidator.sol:35-42 |
