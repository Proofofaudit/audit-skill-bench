# Security Audit Report: forefy autonomous-audit case-007 (AuctionFactory, DutchAuction)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (AuctionFactory.sol, DutchAuction.sol, interfaces/)`.

Summary: 0 proved, 5 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

None.

## 2. Confirmed (Unproven)

### [HIGH] No end-of-auction state: buy keeps working after the auction ends and recoverUnsoldTokens can be called repeatedly, so buyers pay ETH for tokens that were already returned to the seller  (HS-002)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/DutchAuction.sol` lines 58-89, `buy, recoverUnsoldTokens`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; no proof

buy has no `block.timestamp < startTime + duration` check and `settled` is never set. recoverUnsoldTokens sends tokensForSale - tokensSold to the seller but does not update tokensSold or set a flag, so it can be called again whenever the contract holds tokens. After the seller recovers the unsold tokens, buy still accepts ETH at reservePrice because tokensSold has not changed; token.transfer then has no balance (reverting tokens) or returns false (unchecked, buyer pays and gets nothing). The seller can also repeat recoverUnsoldTokens to pull tokens that belong to pending buyers.

**Impact:** Buyers lose ETH; seller can take both the proceeds and the tokens.

**Exploit sketch:**

1. Auction ends with 100 unsold
1. Seller recoverUnsoldTokens (gets 100)
1. Buyer buy(50) at reserve price: ETH accepted, transfer fails silently for false-returning token
1. Seller withdrawProceeds

Numeric example: Buyer pays 50 * reserve, receives 0 tokens.

**Remediation:** Reject buys after the end, mark the auction settled in recoverUnsoldTokens and add tokensSold += unsold (or a recovered flag).

### [MEDIUM] buy sends the ETH refund before updating tokensSold, so a re-entrant buyer bypasses the tokensForSale cap  (HS-001)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** reentrancy | **Proof:** none
- **Location:** `src/DutchAuction.sol` lines 58-71, `buy`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; no proof

buy checks tokensSold + tokenAmount <= tokensForSale, then refunds excess via msg.sender.call (line 65) before tokensSold += tokenAmount (line 68). A buyer contract that overpays re-enters buy from receive(); each nested call passes the cap check against the stale tokensSold. Total sold exceeds tokensForSale and the contract's token balance beyond the allocation (or tokens owed to others) is taken; afterwards remainingTokens()/recoverUnsoldTokens underflow and revert, locking the seller's recovery.

**Impact:** Overselling beyond the allocation; seller recovery bricked.

**Exploit sketch:**

1. Attacker contract buy(tokensForSale) with excess ETH
1. In receive() re-enter buy(tokensForSale) with excess
1. Both pass the cap; tokensSold = 2*tokensForSale

Numeric example: tokensForSale 100, attacker gets 200 if the contract holds 200; recoverUnsoldTokens then reverts on 100-200 underflow.

**Remediation:** Update tokensSold before the refund (CEI) and add nonReentrant.

### [MEDIUM] Purchase cost rounds down and assumes 18-decimal tokens, allowing free or underpriced purchases  (HS-003)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** math_rounding | **Proof:** none
- **Location:** `src/DutchAuction.sol` lines 58-63, `buy`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

cost = tokenAmount * price / 1e18 truncates toward zero. Any tokenAmount with tokenAmount*price < 1e18 costs 0 wei, and buyers can split purchases into many free or underpriced chunks. For tokens with fewer than 18 decimals (e.g. 6), price per whole token is misinterpreted and most purchases cost (nearly) nothing.

**Impact:** Tokens sold below price; for low-decimal tokens the whole sale can be taken nearly free.

**Remediation:** Round cost up and scale by 10**token.decimals().

### [MEDIUM] Auctions are never funded by the factory and token.transfer return values are unchecked, so buyers can pay without receiving tokens  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/DutchAuction.sol` lines 58-89, `AuctionFactory.createAuction, DutchAuction.buy, recoverUnsoldTokens`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; no proof

createAuction deploys an auction but never transfers tokensForSale from the seller, and nothing checks the auction's balance before buy accepts ETH. token.transfer results (lines 69, 86) are ignored. With a false-returning token, or an unfunded/underfunded auction and such a token, buy takes ETH and delivers nothing; the seller withdraws the ETH.

**Impact:** Buyer loss of funds.

**Remediation:** Pull tokensForSale in createAuction (or require balance) and use SafeERC20.

### [LOW] AuctionFactory does not compile: DutchAuction is used without being imported  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** other | **Proof:** none
- **Location:** `src/AuctionFactory.sol` lines 47-54, `createAuction`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

AuctionFactory.sol references DutchAuction (line 47) but neither imports DutchAuction.sol nor declares it (only an unused DutchAuctionLike interface). solc fails with error 7920; the factory cannot be deployed.

**Impact:** Factory undeployable.

**Remediation:** import {DutchAuction} from "./DutchAuction.sol" (and resolve the duplicate IERC20 declaration).

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [MEDIUM] Re-entrant buy combined with recoverUnsoldTokens  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/DutchAuction.sol` lines 58-89, `buy, recoverUnsoldTokens`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Adversarial chain of HS-001 and HS-002.

**Dismissal reason:** No new root cause; fixes of HS-001 (CEI) and HS-002 (terminal state) cover it. Clustered.

DA chain reasoning: ATTACK: Duplicate. VERIFY: Duplicate.

## Static Analysis Summary

Slither: COMPILATION_FAILED (AuctionFactory.sol:47 uses DutchAuction without importing it, error 7920). Aderyn unavailable. Both static tools unavailable: manual-only mode. Foundry PoCs cannot compile against unmodified source, so proofs are `none`.

## System Map Summary

**Components:**

- `AuctionFactory` (src/AuctionFactory.sol): Deploys DutchAuction instances for sellers and tracks them.
- `DutchAuction` (src/DutchAuction.sol): Linear descending-price ETH sale of a fixed number of ERC20 tokens; seller withdraws ETH and recovers unsold tokens after the end.

**Key invariants:**

- INV-001: tokensSold <= tokensForSale.
- INV-002: Buyers who pay receive their tokens; unsold tokens are recovered once and only after the auction ends.
- INV-003: No purchases after the auction ends.
- INV-004: Each token costs at least the current price (no free tokens).
- INV-005: An auction is funded with tokensForSale tokens before buyers can pay.

**Trust assumptions:**

- sellers are untrusted counterparties of buyers
- buyers untrusted; may be contracts
- token arbitrary ERC20

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | callback_liveness | high | buy refunds ETH before updating tokensSold: re-entry bypasses the sold-out cap |
| HS-002 | economic_differential | high | recoverUnsoldTokens is repeatable and buy continues after the end |
| HS-003 | semantic_consistency | medium | cost = tokenAmount*price/1e18 rounds down; assumes 18 decimals |
| HS-004 | token_oracle_statefulness | medium | Unchecked token.transfer and unfunded auctions: buyers pay but receive nothing |
| HS-005 | accounting_entitlement | low | AuctionFactory does not compile (missing import) |
| HS-006 | adversarial_deep | medium | Re-entrant buy + recoverUnsoldTokens double counting |
