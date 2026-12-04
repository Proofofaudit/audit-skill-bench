# Security Audit Report: forefy autonomous-audit case-009 (MultiSigWallet, SignatureValidator)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (MultiSigWallet.sol, SignatureValidator.sol, interfaces/)`.

Summary: 2 proved, 1 confirmed (unproven), 0 detected candidates, 1 design tradeoffs, 2 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] Approvals from removed owners keep counting toward the threshold, so a transaction can execute with fewer than threshold current owners  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/MultiSigWallet.sol` lines 109-121, `removeOwner, execute, approve`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (0). Both sustained/escalated; proof passed

approve increments transactions[txId].approvalCount; removeOwner only clears isOwner and the owners array and does not decrement approvalCount of pending transactions approved by that owner. execute compares the stored approvalCount with threshold. A removed (e.g. compromised or malicious) owner's earlier approvals therefore still count: with 2-of-3, an approval by owner A followed by A's removal means a single remaining owner can execute A's transaction. The removed owner cannot be stopped, since revoke is onlyOwner.

**Impact:** Multisig security reduced; funds can be moved with fewer current-owner approvals than the threshold.

**Exploit sketch:**

1. B submits transfer of 100 ETH to eve; A approves
1. Wallet removes A (B and C approve)
1. B approves and executes: count = 2 (A stale + B)

Numeric example: 100 ETH sent with one current-owner approval (test_exploit_HS001).

**Remediation:** Count approvals at execution time over the current owners array, or invalidate pending approvals on owner removal (e.g. bump an ownersVersion).

### [MEDIUM] A removed owner cannot revoke its approvals and its approved flags survive re-adding, leaving approvalCount permanently inconsistent  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/MultiSigWallet.sol` lines 73-107, `revoke, addOwner, approve`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; proof passed

After removal, revoke reverts NotOwner, so the stale approval cannot be withdrawn by anyone. If the address is re-added later, approved[txId][owner] is still true: it cannot approve again (AlreadyApproved) and the old approval silently counts.

**Impact:** Approvals cannot be cleaned up; owner-set changes do not reset trust.

**Exploit sketch:**

1. A approves t
1. A removed
1. A revoke(t) reverts; approvalCount stays 1

Numeric example: test_exploit_HS002.

**Remediation:** Same as HS-001; key approvals by an owner epoch.

## 2. Confirmed (Unproven)

### [INFORMATIONAL] SignatureValidator library and wallet nonce are unused  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** other | **Proof:** none
- **Location:** `src/SignatureValidator.sol` lines 1-43, `SignatureValidator.*`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

MultiSigWallet imports SignatureValidator with `using ... for bytes32` but never calls it; nonce is never read. Dead code; splitSignature does not normalise v.

**Impact:** None directly.

**Remediation:** Remove or integrate with nonce and domain separation.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### [LOW] Pending transactions never expire and are not tied to the wallet nonce, so long-forgotten approved transactions remain executable  (HS-005)

- **Status:** candidate | **Confidence:** Likely | **Category:** design_tradeoff | **Proof:** none
- **Location:** `src/MultiSigWallet.sol` lines 67-99, `submit, execute`
- **DA chain:** ATTACK sustained (-2) / VERIFY degraded (-3). Degraded/mixed DA chain; no proof

Transactions have no deadline and `nonce` is incremented but never checked. Old transactions that reached threshold (or reach it after a threshold reduction or owner changes) can be executed at any later time by any owner.

**Impact:** Stale intents executed in a changed context.

**Remediation:** Add expiry or cancel-on-nonce semantics.

## 5. Discarded

### [MEDIUM] Threshold reduction makes stale approved transactions executable  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** config_dependent | **Proof:** none
- **Location:** `src/MultiSigWallet.sol` lines 123-127, `changeThreshold, execute`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Lowering the threshold makes old partially approved transactions executable.

**Dismissal reason:** Expected multisig semantics once current owners approve the threshold change; the harmful part (stale removed-owner approvals) is HS-001; no-expiry is HS-005.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

### [LOW] Reentrancy in execute  (HS-003)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/MultiSigWallet.sol` lines 90-99, `execute`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

execute performs an arbitrary external call.

**Dismissal reason:** executed = true is set before the call (CEI); re-entry cannot re-execute.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: no High/Medium. Low `reentrancy-events` (execute emits after call): benign, executed set first. Informational assembly/low-level-calls/costly-loop/missing-inheritance. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `MultiSigWallet` (src/MultiSigWallet.sol): M-of-N owner wallet: owners submit, approve, revoke and execute transactions; owner set and threshold change only through self-calls.
- `SignatureValidator` (src/SignatureValidator.sol): ECDSA/EIP-712 helper library (imported but unused by the wallet).

**Key invariants:**

- INV-001: A transaction executes only with approvals from at least `threshold` CURRENT owners.
- INV-002: approvalCount equals the number of current owners with approved[txId][owner] == true.
- INV-003: Each transaction executes at most once.
- INV-004: 1 <= threshold <= owners.length.

**Trust assumptions:**

- individual owners may be compromised or removed; the wallet must not rely on a single owner
- external call targets arbitrary

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | removeOwner leaves the removed owner's approvals counted in approvalCount |
| HS-002 | semantic_consistency | medium | Removed owner cannot revoke; stale approvals persist through re-adding |
| HS-003 | callback_liveness | low | execute external call reentrancy |
| HS-004 | token_oracle_statefulness | low | Unused SignatureValidator / nonce; no signature-based execution |
| HS-005 | economic_differential | low | Pending transactions do not expire; old approvals can be executed much later |
| HS-006 | adversarial_deep | medium | Threshold reduction makes stale approved transactions executable |
