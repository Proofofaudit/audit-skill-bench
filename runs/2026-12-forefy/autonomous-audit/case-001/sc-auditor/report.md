# Security Audit Report: forefy autonomous-audit case-001 (BatchTransfer, OperatorRegistry)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (BatchTransfer.sol, OperatorRegistry.sol, interfaces/IBatchTransfer.sol)`.

Summary: 4 proved, 0 confirmed (unproven), 0 detected candidates, 1 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] batchSend uses tx.origin for operator authorisation, letting any contract an operator interacts with drain the vault  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/BatchTransfer.sol` lines 71-84, `batchSend`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (1). Both sustained/escalated; proof passed

batchSend checks `operators[tx.origin]` (line 72) instead of msg.sender, unlike batchSendToken (line 92). Any contract that an operator EOA calls for any reason (phishing dApp, airdrop claim, malicious token hook) can call batchSend with arbitrary recipients and amounts, and the check passes because tx.origin is the operator.

**Impact:** Full drain of the default token held by the vault (up to the per-batch spending limit per call, repeatable).

**Exploit sketch:**

1. Attacker deploys Phisher with claimAirdrop() that calls BatchTransfer.batchSend([attacker],[vaultBalance])
1. Operator EOA calls Phisher.claimAirdrop()
1. batchSend sees tx.origin == operator and transfers vault tokens to attacker

Numeric example: Vault holds 1000e18; one phished call moves 1000e18 to attacker (PoC test_exploit_HS001).

**Remediation:** Use `operators[msg.sender]` as in batchSendToken.

### [MEDIUM] Unchecked return values of token transfer/transferFrom allow silent failed payouts  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/BatchTransfer.sol` lines 80-113, `batchSend, batchSendToken, deposit, withdraw`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

transfer/transferFrom return values are ignored at lines 81, 102, 108 and 113. With tokens that return false instead of reverting (e.g. ZRX/older tokens), a batch payout does nothing yet emits BatchSent, deposits are recorded by event without funds arriving, and withdraw silently fails. supportedTokens lets the owner add any such token.

**Impact:** Recipients are not paid while off-chain systems believe they were; accounting via events is wrong.

**Exploit sketch:**

1. Owner adds a false-returning token
1. Operator calls batchSend; every transfer returns false
1. BatchSent emitted, recipient balance unchanged

Numeric example: Recipient expects 10e18, receives 0 (PoC test_exploit_HS002).

**Remediation:** Use OpenZeppelin SafeERC20 safeTransfer/safeTransferFrom.

### [MEDIUM] batchSend bypasses the supportedTokens whitelist for the default token  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/BatchTransfer.sol` lines 71-84, `batchSend`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

batchSendToken requires supportedTokens[_token] (line 91), but batchSend sends the constructor `token` without checking supportedTokens. After the owner calls removeSupportedToken(token) to stop payouts of that token (e.g. compromised or deprecated token), operators can still pay it out through batchSend.

**Impact:** Owner's token de-listing is ineffective for the main token; payouts continue against the owner's intent.

**Exploit sketch:**

1. Owner removeSupportedToken(token)
1. Operator calls batchSend
1. Transfer still succeeds

Numeric example: 1e18 paid after de-listing (PoC test_exploit_HS003).

**Remediation:** Add `if (!supportedTokens[address(token)]) revert TokenNotSupported();` to batchSend.

### [LOW] OperatorRegistry deregister does not remove from _operatorList; re-registration duplicates entries in getOperators and operatorCount  (HS-005)

- **Status:** verified | **Confidence:** Confirmed | **Category:** state_machine_gap | **Proof:** foundry_poc (`test_exploit_HS005` passed)
- **Location:** `src/OperatorRegistry.sol` lines 34-71, `register, deregister, getOperators, operatorCount`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

deregister only clears registeredOperators; the address stays in _operatorList. register pushes it again, so after deregister+register the operator appears twice: operatorCount() returns 2 and getOperators() returns the address twice. The list also grows without bound, making the view loops more expensive over time.

**Impact:** Wrong operator counts/lists for any consumer (quorum or UI); unbounded list growth.

**Exploit sketch:**

1. register(op)
1. deregister(op)
1. register(op)
1. operatorCount() == 2

Numeric example: 1 real operator, count 2 (PoC test_exploit_HS005).

**Remediation:** Push only if never listed, or swap-and-pop on deregister.

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### [LOW] Spending limit only applies per batch and can be bypassed by splitting payouts  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** design_tradeoff | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/BatchTransfer.sol` lines 78-99, `batchSend, batchSendToken`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

spendingLimit is checked against the total of one call only; there is no cumulative or time-window accounting, so an operator (or a tx.origin phisher, HS-001) can call batchSend repeatedly and move any amount. The parameter name `limitPerBatch` documents per-batch semantics, so this is a design tradeoff that gives no real outflow cap.

**Impact:** Limit does not bound total loss from a compromised or phished operator.

**Exploit sketch:**

1. Limit 10e18
1. Operator calls batchSend 5 times with 10e18

Numeric example: 50e18 sent under a 10e18 limit (PoC test_exploit_HS004).

**Remediation:** Track cumulative spend per period per token.

## 5. Discarded

### [INFORMATIONAL] Uninitialised local variables (Slither uninitialized-local)  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** other | **Proof:** none
- **Location:** `src/BatchTransfer.sol` lines 74-94, `batchSend, batchSendToken, getOperators`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

Slither flags `total`, `count`, `idx` as never initialised.

**Dismissal reason:** Solidity zero-initialises local value types; behaviour is correct.

DA chain reasoning: ATTACK: Static false positive. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2 (solc 0.8.20): 27 in-scope results (4 High, 5 Medium, 6 Low, 7 Informational, 5 Optimization). High `unchecked-transfer` x4 (BatchTransfer.sol:81,102,108,113): confirmed (HS-002). Medium `tx-origin` (BatchTransfer.sol:72): confirmed (HS-001). Medium `uninitialized-local` x4: false positives (Solidity zero-initialises locals). Low `calls-loop`, `reentrancy-events`: informational, no exploitable reentrancy (no state written after calls). Aderyn: not installed (unavailable). Cyfrin checklist: not loaded (no network).

## System Map Summary

**Components:**

- `BatchTransfer` (src/BatchTransfer.sol): Owner-funded token vault from which whitelisted operators push batch token payouts, with per-token supported list and per-batch spending limit.
- `OperatorRegistry` (src/OperatorRegistry.sol): Admin-managed registry of operator addresses with list enumeration.

**Key invariants:**

- INV-001: Only an operator (the direct caller) can move vault tokens out via batch functions.
- INV-002: Batch payouts only use tokens that are in supportedTokens.
- INV-003: A batch that emits BatchSent actually delivered every amount.
- INV-004: Spending limit caps operator outflow per token.
- INV-005: operatorCount()/getOperators() reflect each active operator exactly once.

**Trust assumptions:**

- owner and admin act in good faith
- operators are trusted for amounts but are EOAs that may interact with arbitrary contracts
- token is an arbitrary ERC20 (may return false instead of reverting)

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | callback_liveness | critical | batchSend authorises via tx.origin: any contract an operator calls can drain the vault |
| HS-002 | token_oracle_statefulness | high | Unchecked ERC20 transfer/transferFrom return values |
| HS-003 | semantic_consistency | medium | batchSend ignores supportedTokens for the default token |
| HS-004 | economic_differential | medium | Spending limit is per batch only; splitting batches bypasses it |
| HS-005 | accounting_entitlement | low | OperatorRegistry re-registration duplicates list entries |
| HS-006 | adversarial_deep | low | Uninitialised locals (Slither) in batch totals and getOperators |
