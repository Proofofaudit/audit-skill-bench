# Security Audit Report: forefy logic-and-arithmetics case-008 (DEXRouter)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (DEXRouter.sol, interfaces/IDEX.sol)`.

Summary: 4 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 0 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] swapWithPermit's deadline check is inverted: it rejects swaps before the deadline and accepts only expired ones  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/DEXRouter.sol` lines 90-102, `swapWithPermit`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

swapWithPermit requires block.timestamp >= deadline (line 97), the opposite of swapExactTokensForTokens (deadline >= block.timestamp). A user-supplied deadline protects nothing: the swap cannot run while valid, and any stale transaction can be executed at any time after its deadline at unfavourable prices.

**Impact:** Deadline protection reversed; stale swaps executable indefinitely.

**Exploit sketch:**

1. swapWithPermit with deadline now+1h reverts 'not ready'
1. after 2h, same call with an expired deadline succeeds

Numeric example: test_exploit_HS001.

**Remediation:** require(block.timestamp <= deadline).

### [MEDIUM] swapExactTokensForTokens transfers no tokens but credits accumulatedFees, so anyone can inflate fees and break collectFees  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/DEXRouter.sol` lines 74-88, `swapExactTokensForTokens, collectFees`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

The function only computes amountOut, adds amountIn - amountOut to accumulatedFees and emits SwapExecuted; there is no transferFrom of tokenIn or delivery of tokenOut. Any caller can set accumulatedFees to an arbitrary value; collectFees then tries to transfer that amount of the chosen token and reverts (or drains unrelated balances held by the router). Integrators receive a successful return with no tokens.

**Impact:** Broken swaps; fee accounting manipulable; owner fee collection DoS.

**Exploit sketch:**

1. Eve swapExactTokensForTokens(1e30, ...)
1. accumulatedFees = 3e27
1. collectFees reverts

Numeric example: test_exploit_HS002.

**Remediation:** Pull tokenIn, route through registered pairs, and track fees per token.

### [MEDIUM] swapWithPermitAndSig reverts if the permit was already used, so anyone can front-run the permit and grief the swap  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/DEXRouter.sol` lines 104-124, `swapWithPermitAndSig`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

The router calls permit unconditionally. An observer copies v,r,s from the pending transaction and calls token.permit directly; the nonce is consumed and the user's swap reverts. The allowance was in fact granted, so the call should continue (try/catch with allowance check).

**Impact:** Permit-based swaps can be denied by any mempool observer.

**Exploit sketch:**

1. Alice submits swapWithPermitAndSig
1. Eve front-runs token.permit with the same signature
1. Alice's tx reverts

Numeric example: test_exploit_HS003.

**Remediation:** Wrap permit in try/catch and proceed if allowance is sufficient.

### [MEDIUM] swapWithPermitAndSig returns tokenIn minus fee instead of swapping, and the fee is never added to accumulatedFees  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/DEXRouter.sol` lines 116-124, `swapWithPermitAndSig`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

The function pulls tokenIn, then transfers amountOut of the same tokenIn back to `to`; path is ignored and tokenIn is not checked against path[0]. The fee (amountIn - amountOut) stays in the router but accumulatedFees is not increased, so it can only be collected by accident through the shared counter.

**Impact:** Users pay a fee for no swap; fees stranded or misattributed.

**Exploit sketch:**

1. swapWithPermitAndSig(100)
1. user receives 99.7 tokenIn, router keeps 0.3, accumulatedFees 0

Numeric example: test_exploit_HS004.

**Remediation:** Perform the swap along path and account fees per token.

## 2. Confirmed (Unproven)

### [LOW] swapWithPermit hardcodes a 3% fee (amountIn * 97 / 100) instead of feeBps and records no fee  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/DEXRouter.sol` lines 99-100, `swapWithPermit`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

Other paths use feeBps (capped at 10%, default set by owner); swapWithPermit always charges 3%, ignoring setFeeBps, and does not add it to accumulatedFees. It also moves no tokens.

**Impact:** Inconsistent pricing between paths.

**Remediation:** Use feeBps and shared swap logic.

### [LOW] accumulatedFees is a single counter for all tokens while collectFees takes a token parameter  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/DEXRouter.sol` lines 138-143, `collectFees`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Fees in different tokens are summed into one number, and collectFees(token) pays that sum in whichever token is chosen, mixing units across tokens with different decimals and values.

**Impact:** Wrong fee withdrawals.

**Remediation:** mapping(token => fees).

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

None.

## Static Analysis Summary

Slither 0.11.2: Medium `unused-return` in getPairReserves (timestamp ignored): benign. Low `timestamp` x3: deadline comparisons, one of them inverted (HS-001). Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `DEXRouter` (src/DEXRouter.sol): Router with three swap entry points (plain, 'with permit' and permit+signature), configurable fee in bps, pair registry and owner fee collection.

**Key invariants:**

- INV-001: Swaps execute only before their deadline.
- INV-002: accumulatedFees equals fee tokens actually held, per token.
- INV-003: A swap transfers tokenIn from the user and delivers path[last] to `to`.
- INV-004: Fee charged equals feeBps on every path.

**Trust assumptions:**

- owner honest
- users/relayers untrusted
- permit signatures are public in the mempool

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | semantic_consistency | high | swapWithPermit deadline comparison inverted |
| HS-002 | accounting_entitlement | high | swapExactTokensForTokens moves no tokens but increments accumulatedFees |
| HS-003 | token_oracle_statefulness | medium | Permit front-running DoS in swapWithPermitAndSig |
| HS-004 | accounting_entitlement | medium | swapWithPermitAndSig fee not accounted; returns tokenIn instead of swapping |
| HS-005 | semantic_consistency | low | swapWithPermit hardcodes a 3% fee instead of feeBps |
| HS-006 | economic_differential | low | Single accumulatedFees counter across tokens |
