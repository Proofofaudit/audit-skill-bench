# Security Audit Report: forefy autonomous-audit case-004 (EscrowVault, FeeCollector)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (EscrowVault.sol, FeeCollector.sol, interfaces/IVault.sol)`.

Summary: 0 proved, 5 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

None.

## 2. Confirmed (Unproven)

### [HIGH] Reentrancy in withdrawTo: ETH is sent before deposits is zeroed and the function has no nonReentrant guard, so an attacker can drain the vault  (HS-001)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** reentrancy | **Proof:** none
- **Location:** `src/EscrowVault.sol` lines 39-51, `withdrawTo`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; no proof

withdrawTo reads deposits[msg.sender], calls `to.call{value: amount - fee}` (line 43) and only then sets deposits[msg.sender] = 0 (line 45). Unlike deposit and cancel, it has no nonReentrant modifier. An attacker contract passes itself as `to`; in receive() it re-enters withdrawTo (or cancel, whose guard is not held because withdrawTo never set _locked) and is paid again from the same stale balance, until the vault is empty.

**Impact:** Theft of all ETH deposited by other users.

**Exploit sketch:**

1. Victims deposit 10 ETH total
1. Attacker deposits 1 ETH
1. Attacker withdrawTo(attackerContract); receive() re-enters withdrawTo / cancel while deposits[attacker] is still 1 ETH
1. Repeat until vault balance < 1 ETH

Numeric example: Vault 11 ETH; attacker deposit 1 ETH yields ~11 ETH (each loop pays 0.995 ETH at tier 0 50 bps, or 1 ETH via cancel).

**Remediation:** Add nonReentrant and zero deposits before the external call (CEI).

### [MEDIUM] Nominated recipient is never enforced: withdrawTo pays any address the depositor passes, and recipients/updateRecipient have no effect  (HS-002)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/EscrowVault.sol` lines 32-67, `deposit, withdrawTo, updateRecipient`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; no proof

deposit stores recipients[msg.sender] and updateRecipient lets the depositor change it, but withdrawTo ignores the mapping and sends to the caller-supplied `to`. The escrow never delivers to the nominated recipient; the depositor can always redirect or reclaim, and cancel also returns funds at any time. The recipient has no protection.

**Impact:** Escrow semantics broken; recipient can be denied funds at will.

**Remediation:** Pay recipients[msg.sender] (or require to == recipients[msg.sender]).

### [LOW] Fees bypass FeeCollector.collectFee, so collectedFees is never updated  (HS-003)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** accounting_entitlement | **Proof:** none
- **Location:** `src/EscrowVault.sol` lines 42-49, `withdrawTo`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

withdrawTo computes the fee with computeFee and sends it via a plain call to receive(); collectFee (which records collectedFees and emits FeeCollected) is never used, so on-chain fee accounting stays 0.

**Impact:** Fee accounting/events wrong; funds still reach FeeCollector.

**Remediation:** Call collectFee{value: fee}(depositor, amount).

### [LOW] EscrowVault does not compile: FeeCollector(_feeCollector) needs a payable address  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** other | **Proof:** none
- **Location:** `src/EscrowVault.sol` lines 28-30, `constructor`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

FeeCollector has a payable receive(), so solc >=0.8 rejects the explicit conversion from a non-payable address (error 7398). The contract cannot be deployed as written.

**Impact:** System cannot be deployed until fixed.

**Remediation:** FeeCollector(payable(_feeCollector)).

### [LOW] collectFee is callable by anyone and credits collectedFees without receiving value  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** access_control | **Proof:** none
- **Location:** `src/FeeCollector.sol` lines 54-59, `collectFee`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; no proof

collectFee has no caller restriction and does not check msg.value == fee; any address can inflate collectedFees[msg.sender] and emit fake FeeCollected events.

**Impact:** Spoofed fee records; no ETH at risk since withdrawFees uses balance.

**Remediation:** Restrict to registered vaults and require msg.value == fee.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [HIGH] Cross-function re-entry withdrawTo -> cancel double-pays a deposit  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/EscrowVault.sol` lines 39-60, `withdrawTo, cancel`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Adversarial chain of HS-001: during withdrawTo's callback the attacker calls cancel, which is guarded but the lock is free.

**Dismissal reason:** Same root cause and fix as HS-001 (CEI + nonReentrant on withdrawTo); clustered into HS-001.

DA chain reasoning: ATTACK: Duplicate. VERIFY: Duplicate.

## Static Analysis Summary

Slither: COMPILATION_FAILED (solc 0.8.20 error 7398 at EscrowVault.sol:29, `FeeCollector(_feeCollector)` from non-payable address to a contract with a payable receive). Aderyn unavailable. SETUP warning: both static tools unavailable, audit proceeds in manual-only mode. Foundry PoCs cannot be compiled against unmodified source (the ATTACK prompt forbids modifying source), so all proofs are `none`.

## System Map Summary

**Components:**

- `EscrowVault` (src/EscrowVault.sol): Holds ETH deposits per depositor with a nominated recipient; depositor withdraws (minus tiered fee) or cancels.
- `FeeCollector` (src/FeeCollector.sol): Admin-configured fee tiers in bps per depositor; receives fees and lets the admin withdraw them.

**Key invariants:**

- INV-001: Vault ETH balance >= sum(deposits); a depositor withdraws at most their deposit.
- INV-002: Withdrawn funds go to the depositor's nominated recipient.
- INV-003: collectedFees reflects fees actually received.
- INV-004: The system can be deployed and wired (EscrowVault -> FeeCollector).

**Trust assumptions:**

- FeeCollector admin honest
- depositors untrusted; `to` in withdrawTo is attacker-controlled

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | callback_liveness | critical | withdrawTo pays before zeroing deposits and lacks nonReentrant: re-entry drains the vault |
| HS-002 | semantic_consistency | medium | recipients mapping is never used; withdrawTo sends to any caller-chosen address |
| HS-003 | accounting_entitlement | low | Fees sent via plain call to receive(), collectFee never called, collectedFees always 0 |
| HS-004 | token_oracle_statefulness | medium | EscrowVault does not compile (FeeCollector cast needs payable) |
| HS-005 | economic_differential | low | FeeCollector.collectFee is public and payable: anyone can inflate collectedFees |
| HS-006 | adversarial_deep | high | Cross-function re-entry withdrawTo -> cancel double-pays a deposit |
