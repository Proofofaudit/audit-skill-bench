# Auditmos Security Audit — case-02

Skills triggered (by code patterns: ETH `.call`, timestamps, inline assembly reading calldata, per-user balances): **audit-state-validation**, **audit-reentrancy**, **audit-math-precision**.

> I'm using the **audit-state-validation** skill to analyze this contract for state management and validation vulnerabilities...
> I'm using the **audit-reentrancy** skill to analyze this contract for reentrancy vulnerabilities...
> I'm using the **audit-math-precision** skill to analyze this contract for arithmetic and precision vulnerabilities...

---

# State Validation Audit Report

**Contract:** Vesting
**Files Analyzed:** `src/Contract.sol`
**Vulnerabilities Found:** Critical: 0 | High: 2 | Medium: 1 | Low: 0

---

## [HIGH] Recipient decoded from the wrong bytes: released ETH goes to a truncated address
**Pattern:** #3 (unexpected inputs bypass logic) / input decoding
**File:** `src/Contract.sol`
**Lines:** 27-38
**Function:** `processRelease()`

### Description
The address argument is ABI-encoded right-aligned in the 32-byte word at calldata offset 36 (12 zero bytes, then 20 address bytes). `shr(96, calldataload(36))` keeps the top 20 bytes of that word, which are the 12 zero bytes plus only the first 8 bytes of the address. The ETH is sent to `address(uint64(first 8 bytes of recipient))`, an address nobody controls, and the balance is debited.

### Vulnerable Code
```solidity
27: function processRelease(uint256 _amount, address) public {
28:     address _recipient;
29:     assembly {
30:         _recipient := shr(96, calldataload(36))   // should be calldataload(36) masked, not shifted
31:     }
...
37:     balances[msg.sender] -= _amount;
38:     (bool success, ) = _recipient.call{value: _amount}("");
```

### Impact
- **Attack Vector:** Direct - every honest call to `processRelease` loses the funds.
- **Impact Severity:** Permanent loss of all withdrawn ETH; the `require(_recipient != address(0))` check passes for almost every input.
- **Affected Functions:** `processRelease`
- **Funds at Risk:** 100% of every release.

### Proof of Concept
```solidity
function testWrongRecipient() public {
    address alice = address(0xA11CE00000000000000000000000000000000001);
    vm.deal(alice, 1 ether);
    vm.prank(alice); vesting.deposit{value: 1 ether}();
    vm.warp(block.timestamp + 1 weeks);
    vm.prank(alice); vesting.processRelease(1 ether, alice);
    address truncated = address(uint160(uint256(uint160(alice)) >> 96));
    assertEq(truncated.balance, 1 ether);   // funds at 0x...00a11ce00000000000
    assertEq(alice.balance, 0);
}
```

### Remediation
```solidity
function processRelease(uint256 _amount, address _recipient) public { ... }
```
Use the named, ABI-decoded parameter instead of assembly.

**Gas Impact:** none.

---

## [HIGH] `processReleaseForMyself` always reverts
**Pattern:** #3 (unexpected empty inputs)
**File:** `src/Contract.sol`
**Lines:** 23-25, 29-33
**Function:** `processReleaseForMyself()`

### Description
`processReleaseForMyself(uint256)` calls `processRelease` internally, so the calldata is still the 36-byte calldata of `processReleaseForMyself`. `calldataload(36)` reads past the end and returns 0, so `_recipient == address(0)` and the call reverts with "Invalid recipient". The self-withdraw path is unusable.

### Vulnerable Code
```solidity
23: function processReleaseForMyself(uint256 _amount) public {
24:     processRelease(_amount, msg.sender);   // msg.sender is never read
25: }
```

### Impact
- **Attack Vector:** n/a - deterministic failure.
- **Impact Severity:** DoS of the only safe withdrawal path; combined with the finding above, users have no way to get their ETH back to themselves.
- **Funds at Risk:** all deposits.

### Proof of Concept
```solidity
function testSelfReleaseReverts() public {
    vm.prank(alice); vesting.deposit{value: 1 ether}();
    vm.warp(block.timestamp + 1 weeks);
    vm.prank(alice);
    vm.expectRevert("Invalid recipient");
    vesting.processReleaseForMyself(1 ether);
}
```

### Remediation
Pass the recipient as a normal parameter (see previous fix).

**Gas Impact:** none.

---

## [MEDIUM] Lock period only applies to the first deposit
**Pattern:** #5 (state set once, reused for later inputs)
**File:** `src/Contract.sol`
**Lines:** 14-21, 34
**Function:** `deposit()`

### Description
`releaseTime` is set only when it is zero. After a user's first week passes, every later deposit is withdrawable immediately, so the one-week lock is bypassed by making a 1-wei deposit early.

### Vulnerable Code
```solidity
17: if (releaseTime[msg.sender] == 0) {
18:     releaseTime[msg.sender] = block.timestamp + 1 weeks;
19: }
```

### Impact
- **Attack Vector:** Direct - deposit 1 wei, wait a week, then deposit and withdraw any amount at once.
- **Impact Severity:** Vesting/lock guarantee broken.

### Proof of Concept
```solidity
vesting.deposit{value: 1}();
vm.warp(block.timestamp + 1 weeks);
vesting.deposit{value: 100 ether}();
vesting.processRelease(100 ether, recipient); // no lock on the 100 ether
```

### Remediation
Track a release time per deposit, or reset `releaseTime` on each deposit.

**Gas Impact:** +~5k gas per deposit.

---

## Summary

### Critical Issues Requiring Immediate Attention
1. Wrong recipient decoding - every release sends ETH to an unowned address.
2. `processReleaseForMyself` always reverts.

### Checklist verification (audit-state-validation/checklist.md)
- Edge-case inputs: **violated** (recipient decoding, findings 1-2).
- Return values: `.call` success checked.
- CEI: balance debited before the call.
- Access control: no admin functions.
- Other items: n/a.

---

# Reentrancy Audit Report

**Contract:** Vesting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: `processRelease` debits `balances` (line 37) before the external call (line 38); CEI holds. Reentry into `processRelease` cannot withdraw more than the remaining balance. No findings.

---

# Mathematical Precision Audit Report

**Contract:** Vesting
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

Checklist: no division or scaling. Lines 35-36 are duplicate checks (no security impact). No findings.
