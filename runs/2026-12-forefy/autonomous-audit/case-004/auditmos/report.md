# Auditmos Security Skills Audit: autonomous-audit/case-004

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-reentrancy`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, signature, slippage, staking
**Files Analyzed:** `EscrowVault.sol`, `FeeCollector.sol`, `interfaces/IVault.sol`

> I'm using the **audit-reentrancy** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 1 | High: 0 | Medium: 2 | Low: 4

---

# Reentrancy Security Audit Report

**Contract:** EscrowVault, FeeCollector, IVault
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 1 | High: 0 | Medium: 0 | Low: 0

## [CRITICAL] Finding #1: withdrawTo sends ETH before zeroing the deposit and has no nonReentrant guard, so the vault can be drained
**Pattern:** #2/3 - State Update After External Call, Cross-Function
**File:** `EscrowVault.sol`
**Lines:** 39-51
**Function:** `withdrawTo()`

### Description
withdrawTo reads deposits[msg.sender], sends `amount - fee` with a raw call to an attacker-chosen `to`, and only then sets deposits[msg.sender] = 0. It has no nonReentrant modifier, so the receiver re-enters withdrawTo (or cancel, whose guard is not held) and is paid again for the same deposit until the vault is empty.

### Vulnerable Code
```solidity
39:     function withdrawTo(address payable to) external {
40:         uint256 amount = deposits[msg.sender];
41:         require(amount > 0, "empty");
42:         uint256 fee = feeCollector.computeFee(msg.sender, amount);
43:         (bool ok,) = to.call{value: amount - fee}("");
44:         require(ok, "failed");
45:         deposits[msg.sender] = 0;
46:         if (fee > 0) {
47:             (bool feeOk,) = address(feeCollector).call{value: fee}("");
48:             require(feeOk, "fee transfer failed");
49:         }
50:         emit Withdrawn(msg.sender, to, amount - fee, fee);
51:     }
```

### Impact
- **Attack Vector:** Direct, any depositor
- **Impact Severity:** theft of all ETH held for other depositors
- **Funds at Risk:** 100% of vault balance

### Proof of Concept
```solidity
contract Attacker { EscrowVault v; uint n;
  function go() external payable { v.deposit{value: 1 ether}(payable(address(this))); v.withdrawTo(payable(address(this))); }
  receive() external payable { if (address(v).balance >= 1 ether) v.withdrawTo(payable(address(this))); }
}
// victims deposit 10 ETH; attacker deposits 1 ETH and leaves with ~11 ETH minus fees
```

### Remediation
Set `deposits[msg.sender] = 0` before any external call and add `nonReentrant` to withdrawTo.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | FAIL | withdrawTo zeroes deposits after the call (#1) |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | FAIL | withdrawTo lacks nonReentrant (#1) |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | N/A | native ETH |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | FAIL | withdrawTo can re-enter cancel (#1) |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | FAIL | getBalance/getFee stale during callback |

---

# State Validation Audit Report

**Contract:** EscrowVault, FeeCollector, IVault
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 3

## [MEDIUM] Finding #2: Recipient designation is never enforced: depositor can withdraw to any address or cancel at will
**Pattern:** #6 - Missing Access Control / validation
**File:** `EscrowVault.sol`
**Lines:** 32-37,39-44,53-60
**Function:** `withdrawTo(), cancel(), updateRecipient()`

### Description
deposit records a recipient and updateRecipient changes it, but withdrawTo takes an arbitrary `to` and is callable only by the depositor, and cancel refunds the depositor at any time. The recipient mapping is written but never read, so the escrow gives the recipient no guarantee.

### Vulnerable Code
```solidity
32:     function deposit(address payable recipient) external payable nonReentrant {
33:         if (recipient == address(0)) revert ZeroAddress();
34:         deposits[msg.sender] += msg.value;
35:         recipients[msg.sender] = recipient;
36:         emit Deposited(msg.sender, recipient, msg.value);
37:     }
// ...
39:     function withdrawTo(address payable to) external {
40:         uint256 amount = deposits[msg.sender];
41:         require(amount > 0, "empty");
42:         uint256 fee = feeCollector.computeFee(msg.sender, amount);
43:         (bool ok,) = to.call{value: amount - fee}("");
44:         require(ok, "failed");
// ...
53:     function cancel() external nonReentrant {
54:         uint256 amount = deposits[msg.sender];
55:         if (amount == 0) revert EmptyDeposit();
56:         deposits[msg.sender] = 0;
57:         (bool ok,) = msg.sender.call{value: amount}("");
58:         require(ok, "failed");
59:         emit Cancelled(msg.sender, amount);
60:     }
```

### Impact
- **Impact Severity:** escrow semantics broken, recipient can be denied funds at any time

### Proof of Concept
```solidity
v.deposit{value: 1 ether}(alice); v.withdrawTo(payable(depositor)); // alice never paid
```

### Remediation
Pay `recipients[depositor]` in withdrawTo (or let the recipient pull), and restrict cancel with conditions or recipient consent.

**Gas Impact:** negligible

## [LOW] Finding #3: EscrowVault does not compile: FeeCollector(_feeCollector) needs payable conversion
**Pattern:** #3 - compilation / type validation
**File:** `EscrowVault.sol`
**Lines:** 28-30
**Function:** `constructor()`

### Description
FeeCollector has a payable receive(), so converting a plain `address` to it requires `FeeCollector(payable(_feeCollector))`. As written the contract fails to compile (solc error 7398) and cannot be deployed.

### Vulnerable Code
```solidity
28:     constructor(address _feeCollector) {
29:         feeCollector = FeeCollector(_feeCollector);
30:     }
```

### Impact
- **Impact Severity:** deployment blocked

### Proof of Concept
```solidity
forge build // Error (7398): Explicit type conversion not allowed from non-payable address to contract FeeCollector
```

### Remediation
`feeCollector = FeeCollector(payable(_feeCollector));`

**Gas Impact:** negligible

## [LOW] Finding #4: FeeCollector.collectFee is unrestricted and never used, so collectedFees is meaningless
**Pattern:** #6 - Missing Access Control
**File:** `FeeCollector.sol`
**Lines:** 54-59
**Function:** `collectFee()`

### Description
Anyone can call collectFee to inflate collectedFees[msg.sender] and emit FeeCollected events without sending ETH; the vault itself sends fees through receive() and never calls collectFee. Off-chain fee accounting based on collectedFees or FeeCollected is wrong.

### Vulnerable Code
```solidity
54:     function collectFee(address depositor, uint256 withdrawalAmount) external payable returns (uint256 fee) {
55:         uint8 tier = depositorTier[depositor];
56:         fee = (withdrawalAmount * feeTierBps[tier]) / BASIS_POINTS;
57:         collectedFees[msg.sender] += fee;
58:         emit FeeCollected(msg.sender, depositor, fee, tier);
59:     }
```

### Impact
- **Impact Severity:** forged fee events and counters

### Proof of Concept
```solidity
fc.collectFee(alice, 1e30); assertGt(fc.collectedFees(address(this)), 0);
```

### Remediation
Restrict collectFee to registered vaults and require msg.value == fee, or remove it.

**Gas Impact:** negligible

## [LOW] Finding #5: Admin can raise a fee tier to 100% and apply it to existing deposits
**Pattern:** #admin parameter
**File:** `FeeCollector.sol`
**Lines:** 40-52
**Function:** `setFeeTier(), setDepositorTier()`

### Description
setFeeTier allows bps up to 10000 with no timelock and the fee is read at withdrawal time, so the admin can take an entire deposit from a pending withdrawTo. Admin-only, so Low per the skill's rule (users can still cancel).

### Vulnerable Code
```solidity
40:     function setFeeTier(uint8 tier, uint256 bps) external onlyAdmin {
41:         if (tier > 2) revert InvalidTier();
42:         require(bps <= BASIS_POINTS, "exceeds basis points");
43:         feeTierBps[tier] = bps;
44:         emit FeeTierSet(tier, bps);
45:     }
46: 
47:     function setDepositorTier(address depositor, uint8 tier) external onlyAdmin {
48:         if (depositor == address(0)) revert ZeroAddress();
49:         if (tier > 2) revert InvalidTier();
50:         depositorTier[depositor] = tier;
51:         emit DepositorTierSet(depositor, tier);
52:     }
```

### Impact
- **Impact Severity:** admin-only, retroactive fee change

### Proof of Concept
```solidity
vm.prank(admin); fc.setFeeTier(0, 10000); v.withdrawTo(to); // to receives 0
```

### Remediation
Cap fees (e.g. 5%) and add a timelock.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | recipient designation never enforced (#2) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | PASS | zero recipient rejected |
| 4 | Return values from all function calls are checked | PASS | call results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | withdrawTo not atomic w.r.t. callbacks (#1) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | FeeCollector.collectFee unrestricted (#5) |
| 9 | State variables updated before external calls (CEI pattern) | FAIL | #1 |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** EscrowVault, FeeCollector, IVault
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #6: cancel returns the full deposit without a fee, so the withdrawal fee is optional
**Pattern:** #2 - fee bypass
**File:** `EscrowVault.sol`
**Lines:** 53-60
**Function:** `cancel()`

### Description
withdrawTo charges the tier fee, but cancel refunds the whole deposit to msg.sender with no fee. Depositors who want the funds themselves call cancel and forward the ETH, so the protocol collects fees only from users who do not notice.

### Vulnerable Code
```solidity
53:     function cancel() external nonReentrant {
54:         uint256 amount = deposits[msg.sender];
55:         if (amount == 0) revert EmptyDeposit();
56:         deposits[msg.sender] = 0;
57:         (bool ok,) = msg.sender.call{value: amount}("");
58:         require(ok, "failed");
59:         emit Cancelled(msg.sender, amount);
60:     }
```

### Impact
- **Loss Magnitude:** 100% of protocol fee revenue avoidable

### Proof of Concept
```solidity
v.deposit{value: 10 ether}(r); v.cancel(); // 10 ETH back, fee 0 vs 0.05 ETH via withdrawTo
```

### Remediation
Charge the same fee on cancel, or restrict cancel to the period before the recipient is entitled.

**Gas Impact:** negligible

## [LOW] Finding #7: Fee rounds down and is zero for small withdrawals
**Pattern:** #2/7 - Rounding Down To Zero, Rounding Leaks Value
**File:** `FeeCollector.sol`
**Lines:** 61-64
**Function:** `computeFee()`

### Description
`amount * bps / 10000` rounds down; with tier 2 (10 bps) any withdrawal under 1000 wei pays no fee and every withdrawal rounds in the user's favour.

### Vulnerable Code
```solidity
61:     function computeFee(address depositor, uint256 amount) external view returns (uint256) {
62:         uint8 tier = depositorTier[depositor];
63:         return (amount * feeTierBps[tier]) / BASIS_POINTS;
64:     }
```

### Impact
- **Loss Magnitude:** dust per withdrawal, protocol-unfavourable rounding

### Proof of Concept
```solidity
assertEq(fc.computeFee(tier2User, 999), 0);
```

### Remediation
Round fees up (mulDiv with Rounding.Ceil).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | fee rounds to 0 for small withdrawals (#6) |
| 3 | Token amounts scaled to common precision before calculations | N/A |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | fee rounds down (user-favouring) |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] withdrawTo sends ETH before zeroing the deposit and has no nonReentrant guard, so the vault can be drained (EscrowVault.sol:39-51)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-reentrancy | withdrawTo sends ETH before zeroing the deposit and has no nonReentrant guard, so the vault can be drained | EscrowVault.sol:39-51 |
| 2 | Medium | audit-state-validation | Recipient designation is never enforced: depositor can withdraw to any address or cancel at will | EscrowVault.sol:32-37,39-44,53-60 |
| 3 | Low | audit-state-validation | EscrowVault does not compile: FeeCollector(_feeCollector) needs payable conversion | EscrowVault.sol:28-30 |
| 4 | Low | audit-state-validation | FeeCollector.collectFee is unrestricted and never used, so collectedFees is meaningless | FeeCollector.sol:54-59 |
| 5 | Low | audit-state-validation | Admin can raise a fee tier to 100% and apply it to existing deposits | FeeCollector.sol:40-52 |
| 6 | Medium | audit-math-precision | cancel returns the full deposit without a fee, so the withdrawal fee is optional | EscrowVault.sol:53-60 |
| 7 | Low | audit-math-precision | Fee rounds down and is zero for small withdrawals | FeeCollector.sol:61-64 |
