# Security Audit Report: forefy logic-and-arithmetics case-017 (PermitSwapRouter)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (PermitSwapRouter.sol, interfaces/ISwapRouter.sol)`.

Summary: 2 proved, 3 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [MEDIUM] swapWithPermit reverts if anyone submits the permit first, letting mempool observers grief permit-based swaps  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** token_integration | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/PermitSwapRouter.sol` lines 79-82, `swapWithPermit`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

permit is called unconditionally. Copying v,r,s from the pending transaction and calling token.permit first consumes the nonce, so the swap reverts even though the allowance exists.

**Impact:** DoS of permit swaps; time-sensitive trades fail.

**Exploit sketch:**

1. Eve front-runs token.permit
1. Alice's swapWithPermit reverts

Numeric example: test_exploit_HS001.

**Remediation:** try permit; on failure require allowance >= amountIn.

### [MEDIUM] Protocol fee is only charged in swapExact; swapWithPermit and multiHopSwap swap the full amount, so users bypass the fee  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/PermitSwapRouter.sol` lines 69-122, `swapWithPermit, multiHopSwap`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

swapExact deducts feeBps and adds it to accumulatedFees; swapWithPermit and multiHopSwap pass the entire amountIn to the dex and record no fee. Any user routes through these paths (a 2-element path in multiHopSwap is identical to swapExact) and pays no fee.

**Impact:** Protocol fee revenue lost entirely.

**Exploit sketch:**

1. swapWithPermit 100 -> 100 out
1. swapExact 100 -> 97 out
1. multiHopSwap [A,B] 100 -> 100 out

Numeric example: test_exploit_HS002.

**Remediation:** Apply the same fee logic in every entry point.

## 2. Confirmed (Unproven)

### [LOW] accumulatedFees is a single counter across tokens while collectFees takes any token  (HS-003)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/PermitSwapRouter.sol` lines 97-133, `swapExact, collectFees`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

Fees in different tokenIn assets are summed into one number; collectFees(token) pays the sum in the chosen token, mixing decimals/values; it can drain or revert.

**Impact:** Wrong fee withdrawals.

**Remediation:** mapping(token => fees).

### [LOW] swapWithPermit ignores the transferFrom return value  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/PermitSwapRouter.sol` lines 82-83, `swapWithPermit`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

Unlike swapExact/multiHopSwap, the result of transferFrom is not checked; with a false-returning token the router swaps its own balance (e.g. accumulated fees) on the user's behalf.

**Impact:** Router-held tokens spent for free with non-standard tokens.

**Remediation:** Check the return value / SafeERC20.

### [LOW] Router never approves the dex for tokenIn  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/PermitSwapRouter.sol` lines 83-117, `swapWithPermit, swapExact, multiHopSwap`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

If IDex.swap pulls tokens with transferFrom, all swaps revert because the router never approves the dex.

**Impact:** Swaps may be non-functional depending on the dex.

**Remediation:** Approve or transfer tokenIn to the dex before swap.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Intermediate hops with minAmountOut 0  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** economic_differential | **Proof:** none
- **Location:** `src/PermitSwapRouter.sol` lines 115-120, `multiHopSwap`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Intermediate swaps pass 0 as min output.

**Dismissal reason:** The final amountOut is checked against minAmountOut, which bounds the total sandwich loss.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` in swapWithPermit (transferFrom result ignored): confirmed (HS-004). Low `reentrancy-benign`, `timestamp` x3: benign (nonReentrant, deadlines). Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `PermitSwapRouter` (src/PermitSwapRouter.sol): Router over an external IDex: permit-based swap, exact-input swap with protocol fee, multi-hop swap; owner fee collection.

**Key invariants:**

- INV-001: All swap paths charge feeBps.
- INV-002: A valid permit swap cannot be denied by third parties.
- INV-003: accumulatedFees per token equals fee tokens held.
- INV-004: Every intermediate hop respects slippage.

**Trust assumptions:**

- owner honest
- dex trusted
- users/mempool observers untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | token_oracle_statefulness | medium | permit front-running DoS |
| HS-002 | economic_differential | medium | Fee only charged in swapExact; swapWithPermit and multiHopSwap bypass it |
| HS-003 | semantic_consistency | low | accumulatedFees single counter for all tokens |
| HS-004 | token_oracle_statefulness | low | Unchecked transferFrom in swapWithPermit |
| HS-005 | callback_liveness | low | Router never approves the dex for tokenIn |
| HS-006 | adversarial_deep | low | Intermediate hops with minAmountOut 0 sandwichable |
