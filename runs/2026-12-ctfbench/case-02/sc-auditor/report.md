# sc-auditor (security-auditor v2.0.0) report: case-02

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: processRelease sends ETH to a wrong address (bad calldata decoding)

- Severity: HIGH | Confidence: Likely | Category: semantic_consistency | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 27-41 (processRelease)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> verified

`processRelease` ignores its `address` parameter and decodes the recipient with `shr(96, calldataload(36))`. ABI-encoded addresses are right-aligned, so this keeps the 12 zero padding bytes plus the first 8 bytes of the address. ETH is sent to an unrelated address and is lost. A left-aligned crafted encoding is rejected by the ABI decoder (PoC), so users cannot release funds to the address they intend.

**Exploit sketch**: processRelease(1 ether, recipient)

**Numeric example**: 1 ether sent to 0x000000000000000000000000BEEF000000000000-style address, recipient gets 0

**Impact**: All released ETH is sent to unowned addresses; depositors lose their funds.

**Remediation**: Name the parameter and use it: `function processRelease(uint256 _amount, address _recipient)`.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

### HS-002: processReleaseForMyself always reverts (reads recipient past end of calldata)

- Severity: MEDIUM | Confidence: Likely | Category: callback_liveness | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 23-33 (processReleaseForMyself)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> verified

`processReleaseForMyself` calls `processRelease` internally; the assembly still reads the outer calldata at offset 36, which is past the end of the 36-byte call, so the recipient is 0 and the call reverts. The self-release path is unusable; combined with HS-001, depositors have no working way to withdraw to themselves.

**Exploit sketch**: processReleaseForMyself(x)

**Numeric example**: calldata length 36; calldataload(36) = 0

**Impact**: Self-withdrawal function is permanently broken.

**Remediation**: Pass the recipient explicitly to an internal function.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

### HS-003: Later deposits bypass the one-week lock

- Severity: LOW | Confidence: Likely | Category: state_machine_gap | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 14-21 (deposit)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

`releaseTime` is written only when it is zero, so any deposit made after the first lock expires is withdrawable immediately. The one-week lock applies only to the first deposit.

**Exploit sketch**: deposit(1 wei) -> wait 1 week -> deposit(N) -> release N

**Numeric example**: 5 ether deposit after lock expiry is releasable at once

**Impact**: Vesting/lock guarantee does not hold for subsequent deposits.

**Remediation**: Reset or extend releaseTime on each deposit, or track locks per deposit.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS003`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### HS-004: Reentrancy via recipient call in processRelease

- Severity: LOW | Confidence: Possible | Category: reentrancy | Status: discarded | Proof: none
- Location: src/Contract.sol lines 37-40 (processRelease)
- DA chain: attack=invalidated (-6), verify=invalidated (-6); No conflict (invalidated/invalidated); standard matrix -> discarded

External call to the recipient happens after the balance update; the hotspot asked whether re-entry could double-withdraw.

**Impact**: None.

**Remediation**: None needed.

**Dismissal reason**: balance decremented before external call (line 37)

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 1, 'low': 3, 'informational': 5}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - incorrect-equality: 1 (likely false positive)
  - reentrancy-events: 1 (likely false positive)
  - timestamp: 2 (likely false positive)
  - assembly: 1 (likely real)
  - low-level-calls: 1 (likely false positive)

## System Map Summary

- **Vesting** (src/Contract.sol): Holds ETH deposits per user, locked one week after the first deposit, then releasable to a recipient. Roles: none.

Key invariants:
- INV-001 (local): Released ETH reaches the recipient address the caller specifies
- INV-002 (system): Depositors can always withdraw their unlocked funds (liveness)
- INV-003 (local): Every deposit is locked for 1 week

Hotspots (HUNT, merged and ranked):
- HS-001 [semantic_consistency, critical] processRelease decodes recipient with shr(96, calldataload(36)): left-padded ABI address becomes a different address
- HS-002 [callback_liveness, high] processReleaseForMyself always reverts: internal call reads calldata offset 36 beyond its 36-byte calldata
- HS-003 [economic_differential, medium] releaseTime set only on first deposit: later deposits are not locked
- HS-004 [callback_liveness, low] External call to recipient in processRelease (reentrancy check)
