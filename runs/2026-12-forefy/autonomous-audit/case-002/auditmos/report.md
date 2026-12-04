# Auditmos Security Skills Audit: autonomous-audit/case-002

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-state-validation`, `audit-reentrancy`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, math-precision, oracle, signature, slippage, staking
**Files Analyzed:** `ConditionalEscrow.sol`, `EscrowFactory.sol`, `interfaces/IEscrow.sol`

> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...

**Overall:** Critical: 0 | High: 2 | Medium: 1 | Low: 2

---

# State Validation Audit Report

**Contract:** ConditionalEscrow, EscrowFactory, IEscrow
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 2 | Medium: 1 | Low: 2

## [HIGH] Finding #1: Depositor can refund at any time, including after releaseBlock and during a dispute
**Pattern:** #8/1 - multi-step process not enforced
**File:** `ConditionalEscrow.sol`
**Lines:** 63-70
**Function:** `refund()`

### Description
refund only checks the caller and the settled flag. Unlike ConditionalEscrowMinimal.refundToDepositor (which requires block.number < releaseBlock), there is no time limit and no check of e.disputed. The depositor can take the funds back after the release condition is met, or front-run the arbitrator's resolveDispute(id, true).

### Vulnerable Code
```solidity
63:     function refund(uint256 id) external {
64:         Escrow storage e = escrows[id];
65:         require(msg.sender == e.depositor, "not depositor");
66:         require(!e.settled, "settled");
67:         e.settled = true;
68:         e.depositor.transfer(e.amount);
69:         emit Refunded(id);
70:     }
```

### Impact
- **Attack Vector:** Direct, by the depositor (a non-privileged party)
- **Impact Severity:** recipient loses the escrowed amount that was due; arbitration is meaningless
- **Funds at Risk:** 100% of each escrow

### Proof of Concept
```solidity
uint id = esc.create{value: 1 ether}(recipient, block.number + 10);
vm.roll(block.number + 100); // release condition met
vm.prank(depositor); esc.refund(id); // succeeds, recipient gets nothing
```

### Remediation
Require `block.number < e.releaseBlock` and `!e.disputed` in refund.

**Gas Impact:** negligible

## [HIGH] Finding #2: release ignores the disputed flag, so anyone can release a disputed escrow
**Pattern:** #8 - state check missing
**File:** `ConditionalEscrow.sol`
**Lines:** 54-61
**Function:** `release()`

### Description
release is permissionless and checks only settled and releaseBlock. Once releaseBlock passes, any caller can pay out a disputed escrow to the recipient before the arbitrator rules, overriding the depositor's dispute.

### Vulnerable Code
```solidity
54:     function release(uint256 id) external {
55:         Escrow storage e = escrows[id];
56:         if (e.settled) revert AlreadySettled();
57:         require(block.number >= e.releaseBlock, "not ready");
58:         e.settled = true;
59:         e.recipient.transfer(e.amount);
60:         emit Released(id);
61:     }
```

### Impact
- **Attack Vector:** Direct, recipient or anyone
- **Impact Severity:** dispute mechanism bypassed, depositor loses funds the arbitrator could have refunded

### Proof of Concept
```solidity
vm.prank(depositor); esc.raiseDispute(id);
vm.roll(releaseBlock); esc.release(id); // paid to recipient despite dispute
```

### Remediation
Add `require(!e.disputed, "disputed");` to release.

**Gas Impact:** negligible

## [MEDIUM] Finding #3: Native transfer() with 2300 gas can permanently lock escrowed ETH for contract recipients
**Pattern:** #4 - Unchecked / failing transfers
**File:** `ConditionalEscrow.sol`
**Lines:** 59,68,86,88
**Function:** `release(), refund(), resolveDispute()`

### Description
All payouts use `address.transfer`, which forwards 2300 gas. Smart-wallet or multisig recipients whose receive logic needs more gas make release and resolveDispute(…, true) always revert, and the escrow can then only be refunded (or stays locked if the depositor is also such a contract). The same applies to ConditionalEscrowMinimal.

### Vulnerable Code
```solidity
59:         e.recipient.transfer(e.amount);
// ...
68:         e.depositor.transfer(e.amount);
// ...
86:             e.recipient.transfer(e.amount);
```

### Impact
- **Impact Severity:** DoS of payouts, funds stuck for contract-wallet parties

### Proof of Concept
```solidity
// recipient = Safe-like wallet with receive() using > 2300 gas
vm.roll(releaseBlock); vm.expectRevert(); esc.release(id);
```

### Remediation
Use `(bool ok,) = to.call{value: amt}(""); require(ok);` with CEI already in place, or a pull-payment pattern.

**Gas Impact:** negligible

## [LOW] Finding #4: release accepts non-existent ids
**Pattern:** #5 - Non-Existent ID Manipulation
**File:** `ConditionalEscrow.sol`
**Lines:** 54-61
**Function:** `release()`

### Description
For an id >= nextId the struct is all zero: settled=false and releaseBlock=0, so release passes, transfers 0 wei to address(0), marks it settled and emits Released for an escrow that never existed. Funds are not at risk but events and isSettled() become misleading.

### Vulnerable Code
```solidity
54:     function release(uint256 id) external {
55:         Escrow storage e = escrows[id];
56:         if (e.settled) revert AlreadySettled();
57:         require(block.number >= e.releaseBlock, "not ready");
58:         e.settled = true;
59:         e.recipient.transfer(e.amount);
60:         emit Released(id);
61:     }
```

### Impact
- **Impact Severity:** misleading state and events for indexers

### Proof of Concept
```solidity
esc.release(999); assertTrue(esc.isSettled(999));
```

### Remediation
Require `id < nextId` (or `e.depositor != address(0)`).

**Gas Impact:** negligible

## [LOW] Finding #5: Arbitrator and recipient can be set to address(0)
**Pattern:** #3/1 - zero inputs, single-step role transfer
**File:** `ConditionalEscrow.sol`
**Lines:** 37-44,46-52
**Function:** `constructor(), setArbitrator(), create()`

### Description
setArbitrator is single-step and has no zero check, and the constructor accepts any address. With arbitrator == address(0) disputes can never be resolved. create accepts recipient == address(0), so release burns the ETH.

### Vulnerable Code
```solidity
37:     constructor(address _arbitrator) {
38:         arbitrator = _arbitrator;
39:     }
40: 
41:     function setArbitrator(address _arbitrator) external onlyArbitrator {
42:         arbitrator = _arbitrator;
43:         emit ArbitratorSet(_arbitrator);
44:     }
// ...
46:     function create(address payable recipient, uint256 releaseBlock) external payable returns (uint256 id) {
47:         if (msg.value == 0) revert ZeroValue();
48:         if (releaseBlock <= block.number) revert InvalidReleaseBlock();
49:         id = nextId++;
50:         escrows[id] = Escrow(payable(msg.sender), recipient, msg.value, releaseBlock, false, false);
51:         emit Created(id, msg.sender, recipient, releaseBlock);
52:     }
```

### Impact
- **Impact Severity:** disputes unresolvable; user error burns funds

### Proof of Concept
```solidity
vm.prank(arb); esc.setArbitrator(address(0)); // resolveDispute now uncallable
```

### Remediation
Reject address(0) and use a two-step arbitrator handover.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | resolveDispute path can be bypassed: release/refund ignore the dispute step (#1, #2) |
| 2 | Functions validate array lengths > 0 before processing | N/A | no arrays |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | recipient/arbitrator zero address accepted (#5) |
| 4 | Return values from all function calls are checked | FAIL | transfer() can revert for contract recipients (#3) |
| 5 | State transitions are atomic and cannot be partially completed | PASS | settled set before transfer |
| 6 | ID existence is verified before use | FAIL | release() accepts non-existent ids (#4) |
| 7 | Array parameters have matching length validation | N/A | no arrays |
| 8 | Access control modifiers on all administrative functions | PASS | setArbitrator, resolveDispute are restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A | no pause |
| 11 | Grace periods implemented after unpause events | N/A | no pause |

---

# Reentrancy Security Audit Report

**Contract:** ConditionalEscrow, EscrowFactory, IEscrow
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | settled set before transfer |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | N/A | transfer() forwards 2300 gas |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS |  |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS |  |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Depositor can refund at any time, including after releaseBlock and during a dispute (ConditionalEscrow.sol:63-70)
2. [High] release ignores the disputed flag, so anyone can release a disputed escrow (ConditionalEscrow.sol:54-61)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-state-validation | Depositor can refund at any time, including after releaseBlock and during a dispute | ConditionalEscrow.sol:63-70 |
| 2 | High | audit-state-validation | release ignores the disputed flag, so anyone can release a disputed escrow | ConditionalEscrow.sol:54-61 |
| 3 | Medium | audit-state-validation | Native transfer() with 2300 gas can permanently lock escrowed ETH for contract recipients | ConditionalEscrow.sol:59,68,86,88 |
| 4 | Low | audit-state-validation | release accepts non-existent ids | ConditionalEscrow.sol:54-61 |
| 5 | Low | audit-state-validation | Arbitrator and recipient can be set to address(0) | ConditionalEscrow.sol:37-44,46-52 |
