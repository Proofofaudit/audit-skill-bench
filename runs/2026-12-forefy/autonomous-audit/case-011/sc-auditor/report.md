# Security Audit Report: forefy autonomous-audit case-011 (VestedAirdrop, MerkleLib)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (VestedAirdrop.sol, MerkleLib.sol, interfaces/)`.

Summary: 3 proved, 2 confirmed (unproven), 1 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 7.

## 1. Proved Findings

### [MEDIUM] revokeWindow confiscates tokens that have already vested but are not yet claimed  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/VestedAirdrop.sol` lines 119-128, `revokeWindow, claim`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (0). Both sustained/escalated; proof passed

revokeWindow sends totalAllocation - claimed to the admin and sets revoked, after which claim reverts and claimable returns 0. Vested-but-unclaimed amounts (up to 100% after endTime) are taken together with the unvested part; users have no way to claim what they already earned.

**Impact:** Users lose vested airdrop tokens on revocation.

**Exploit sketch:**

1. Window fully vested for alice (1000)
1. Admin revokeWindow
1. alice claim reverts WindowRevoked

Numeric example: alice loses 1000 vested tokens (test_exploit_HS001).

**Remediation:** On revoke, freeze vesting at revocation time and keep vested amounts claimable; return only the unvested remainder.

### [MEDIUM] Claims are not capped by the window's totalAllocation, so one window can consume tokens of other windows and revokeWindow then underflows  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/VestedAirdrop.sol` lines 90-128, `claim, revokeWindow`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

claim only checks the Merkle proof and the vesting curve per account; w.claimed is never compared with w.totalAllocation. If the tree's leaves sum to more than totalAllocation (off-chain mistake, or the acceleration bonus), the excess is paid from the contract's shared balance that funds other windows. Once claimed > totalAllocation, revokeWindow reverts on underflow and cannot be executed.

**Impact:** Cross-window insolvency; revocation bricked.

**Exploit sketch:**

1. Window totalAllocation 500, tree leaves 1000+1000
1. alice and bob claim 1000 each
1. revokeWindow panics 0x11

Numeric example: 2000 claimed from a 500 window (test_exploit_HS002).

**Remediation:** require(w.claimed + amount <= w.totalAllocation) and track per-window funding.

### [LOW] Merkle leaf is not bound to the window id (doubleLeafHash is unused), so a leaf is valid in every window that includes the same account/amount  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/VestedAirdrop.sol` lines 94-113, `claim, accelerateVesting`
- **DA chain:** ATTACK sustained (-1) / VERIFY degraded (-3). Degraded/mixed DA chain; proof passed

claim and accelerateVesting use leafHash(account, amount) while MerkleLib provides doubleLeafHash(account, windowId, amount). Trees reused or partially overlapping across windows let an account claim the same allocation in each window.

**Impact:** Double claims when roots/leaves are reused across windows.

**Exploit sketch:**

1. Two windows with the same root
1. alice claims in both

Numeric example: 200 claimed for a 100 allocation (test_exploit_HS003).

**Remediation:** Use doubleLeafHash with windowId.

## 2. Confirmed (Unproven)

### [LOW] addWindow does not require the window to be funded  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/VestedAirdrop.sol` lines 62-73, `addWindow`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Windows are created without transferring or checking totalAllocation tokens; all windows share one balance, so late claimants of an underfunded set of windows cannot claim.

**Impact:** Claims fail for late users.

**Remediation:** Pull tokens on addWindow.

### [LOW] Unchecked token.transfer return values  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/VestedAirdrop.sol` lines 100-125, `claim, revokeWindow`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

Return values ignored; a false-returning token marks claims as paid without transferring.

**Impact:** Lost claims with non-standard tokens.

**Remediation:** SafeERC20.

## 3. Detected Candidates

### [LOW] Acceleration bonus front-loads up to 5% of the allocation without any accounting against the window  (HS-004)

- **Status:** candidate | **Confidence:** Possible | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/VestedAirdrop.sol` lines 82-117, `claimable, accelerateVesting`
- **DA chain:** ATTACK degraded (-3) / VERIFY degraded (-3). Degraded/mixed DA chain; no proof

Accelerated accounts get vested + 5% of their allocation immediately (capped at their allocation). The bonus is an advance, not extra tokens, so totals stay within allocations; but accelerateVesting can be applied after the window ended (no effect) or before start (bonus claimable as soon as start passes). The naming 'BONUS' suggests extra tokens while the code only accelerates.

**Impact:** Semantic mismatch; no over-distribution.

**Remediation:** Document or redesign the bonus.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Merkle second-preimage using an intermediate node as a leaf  (HS-007)

- **Status:** discarded | **Confidence:** Possible | **Category:** access_control | **Proof:** none
- **Location:** `src/MerkleLib.sol` lines 5-18, `verify`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Leaves are single-hashed.

**Dismissal reason:** The leaf is computed on-chain from msg.sender and amount (52-byte preimage); an attacker cannot choose it to equal a 64-byte-preimage internal node.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` x2 (claim, revokeWindow): confirmed low (HS-006). Medium `incorrect-equality` (amount == 0): benign. Low `timestamp` x3: benign vesting comparisons. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `VestedAirdrop` (src/VestedAirdrop.sol): Merkle airdrop with linear vesting per window, admin acceleration (+5% bonus) and admin window revocation returning unclaimed tokens.
- `MerkleLib` (src/MerkleLib.sol): Sorted-pair Merkle verification and leaf hashing helpers.

**Key invariants:**

- INV-001: w.claimed <= w.totalAllocation per window; windows do not consume each other's tokens.
- INV-002: A user's vested allocation is claimable by them; revocation affects only unvested tokens.
- INV-003: A leaf entitles its account in exactly one window.
- INV-004: Each account claims at most its allocation per window.

**Trust assumptions:**

- admin honest
- claimants untrusted
- Merkle trees produced off-chain by admin

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | economic_differential | high | revokeWindow confiscates already-vested unclaimed tokens |
| HS-002 | accounting_entitlement | high | No cap of w.claimed by totalAllocation; cross-window token draw; revoke underflow |
| HS-003 | semantic_consistency | medium | Leaf hash does not include windowId (doubleLeafHash unused) |
| HS-004 | accounting_entitlement | medium | Acceleration bonus not reflected in totalAllocation accounting |
| HS-005 | callback_liveness | low | addWindow does not check funding |
| HS-006 | token_oracle_statefulness | low | Unchecked token.transfer |
| HS-007 | adversarial_deep | medium | Merkle second-preimage: intermediate node as leaf |
