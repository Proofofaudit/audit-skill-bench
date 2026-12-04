# Security Audit Report: forefy autonomous-audit case-002 (ConditionalEscrow, EscrowFactory)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (ConditionalEscrow.sol, EscrowFactory.sol incl. ConditionalEscrowMinimal, interfaces/IEscrow.sol)`.

Summary: 4 proved, 1 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] Depositor can refund at any time, including after releaseBlock and during a dispute  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/ConditionalEscrow.sol` lines 63-70, `refund`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

ConditionalEscrow.refund only checks msg.sender == depositor and !settled. There is no `block.number < releaseBlock` check (ConditionalEscrowMinimal.refundToDepositor has one, line 75) and no check of `disputed`. A depositor can receive the goods/service, wait until releaseBlock, and refund before anyone calls release, or front-run the recipient's release transaction. The escrow gives the recipient no guarantee at all.

**Impact:** Recipient loses the full escrowed amount they are owed; escrow guarantee broken.

**Exploit sketch:**

1. Depositor create{value:10 ETH}(rec, now+10)
1. Recipient delivers; block passes releaseBlock
1. Depositor refund(id) (or front-runs release)

Numeric example: 10 ETH back to depositor after releaseBlock, recipient 0 (test_exploit_HS001).

**Remediation:** require(block.number < e.releaseBlock && !e.disputed) in refund.

### [HIGH] release ignores an open dispute, so anyone can settle a disputed escrow and pre-empt the arbitrator  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/ConditionalEscrow.sol` lines 54-61, `release, refund, resolveDispute`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

raiseDispute sets e.disputed = true but neither release (lines 54-61) nor refund checks it. After releaseBlock anyone can call release on a disputed escrow and pay the recipient; the depositor can likewise refund a disputed escrow. resolveDispute then reverts with AlreadySettled. The dispute mechanism protects neither party.

**Impact:** Arbitration is bypassed; the party who disputed (e.g. depositor who did not receive goods) loses the funds.

**Exploit sketch:**

1. Depositor raiseDispute(id)
1. After releaseBlock any account calls release(id)
1. Arbitrator resolveDispute reverts AlreadySettled

Numeric example: 10 ETH released to recipient despite open dispute (test_exploit_HS002).

**Remediation:** In release and refund: require(!e.disputed).

### [MEDIUM] ETH payouts use transfer() (2300 gas); contract recipients cannot be paid and ConditionalEscrowMinimal funds become permanently locked  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/EscrowFactory.sol` lines 65-78, `ConditionalEscrowMinimal.release, ConditionalEscrow.release/refund/resolveDispute`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

All payouts use `address.transfer`, forwarding 2300 gas. A recipient that is a smart wallet / multisig (e.g. Safe proxy) or any contract whose receive() writes storage reverts. In ConditionalEscrowMinimal, release() then always reverts, and after releaseBlock refundToDepositor() is blocked by `block.number < releaseBlock`, so the ETH is locked forever with no recovery path. In ConditionalEscrow the same applies to release and to resolveDispute in the recipient's favour.

**Impact:** Permanent loss of escrowed ETH for contract recipients.

**Exploit sketch:**

1. Depositor deployEscrow for a smart-wallet recipient
1. After releaseBlock release() reverts (out of gas in receive)
1. refundToDepositor reverts 'release block passed'

Numeric example: 5 ETH stuck in the escrow (test_exploit_HS003).

**Remediation:** Use call{value:...}("") with success check (and nonReentrant/CEI, already CEI) or a pull-payment withdraw.

### [LOW] Missing zero-address check on recipient lets release burn the escrowed ETH  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/ConditionalEscrow.sol` lines 46-52, `create, EscrowFactory.deployEscrow`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

create and deployEscrow accept recipient == address(0). Since release is permissionless, anyone can call it after releaseBlock and the ETH is sent to address(0) before the depositor notices and refunds.

**Impact:** Loss of funds on user input error.

**Exploit sketch:**

1. create{value:1 ETH}(address(0), now+1)
1. anyone release(id)

Numeric example: 1 ETH burned (test_exploit_HS004).

**Remediation:** Revert when recipient == address(0).

## 2. Confirmed (Unproven)

### [LOW] Arbitrator can be set to address(0), leaving disputes unresolvable  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** missing_validation | **Proof:** none
- **Location:** `src/ConditionalEscrow.sol` lines 37-44, `constructor, setArbitrator`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Neither the constructor nor setArbitrator rejects address(0). With a zero arbitrator, resolveDispute and setArbitrator are uncallable forever; disputes can only end through release/refund (which ignore disputes, HS-002).

**Impact:** Loss of arbitration function after a misconfiguration.

**Remediation:** Zero-address checks; two-step arbitrator transfer.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Depositor can front-run the recipient's release at releaseBlock to take the funds back  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** economic_differential | **Proof:** none
- **Location:** `src/ConditionalEscrow.sol` lines 54-70, `release, refund`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

At and after releaseBlock both release (anyone) and refund (depositor) are callable; whichever lands first wins. A depositor watching the mempool can front-run release with refund. Same root cause as HS-001 but a distinct ordering race noted by the adversarial lane.

**Dismissal reason:** Duplicate root cause and same fix as HS-001 (time check in refund); clustering by (contract, function, fix_shape) merges it into HS-001.

DA chain reasoning: ATTACK: Duplicate of HS-001. VERIFY: Duplicate confirmed.

## Static Analysis Summary

Slither 0.11.2: High `arbitrary-send-eth` on ConditionalEscrowMinimal.release (EscrowFactory.sol:65): false positive as theft (recipient is fixed at construction) but the push-payment via transfer() feeds HS-003. Low `missing-zero-check` x4 (arbitrator, recipient, depositor): partially confirmed (HS-004, HS-005). Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `ConditionalEscrow` (src/ConditionalEscrow.sol): Multi-escrow ETH contract: depositor locks ETH for a recipient until releaseBlock; either party can raise a dispute that the arbitrator resolves.
- `EscrowFactory` (src/EscrowFactory.sol): Deploys one ConditionalEscrowMinimal per deal and tracks them.
- `ConditionalEscrowMinimal` (src/EscrowFactory.sol): Single-deal escrow: refundable by depositor before releaseBlock, releasable by anyone after.

**Key invariants:**

- INV-001: Once releaseBlock passes, the recipient is entitled to the escrow; the depositor cannot claw it back.
- INV-002: A disputed escrow can only be settled by the arbitrator.
- INV-003: Escrowed ETH can always leave the contract to one of the parties (no permanent lock).
- INV-004: Each escrow is settled exactly once.

**Trust assumptions:**

- arbitrator is honest
- depositor and recipient are mutually untrusted
- recipient may be a contract (multisig/smart wallet)

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | economic_differential | critical | refund has no time or dispute check: depositor can claw back after releaseBlock |
| HS-002 | semantic_consistency | high | release/refund ignore the disputed flag, bypassing arbitration |
| HS-003 | callback_liveness | high | transfer() 2300-gas push payments lock funds for contract recipients |
| HS-004 | token_oracle_statefulness | low | No zero-address check on recipient |
| HS-005 | accounting_entitlement | low | arbitrator can be zero (constructor/setArbitrator), making disputes unresolvable |
| HS-006 | adversarial_deep | medium | Front-running release at releaseBlock with refund (chain of HS-001 + HS-003) |
