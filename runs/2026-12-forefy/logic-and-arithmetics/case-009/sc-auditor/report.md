# Security Audit Report: forefy logic-and-arithmetics case-009 (AuctionHouse)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (AuctionHouse.sol, interfaces/INFTAuction.sol)`.

Summary: 3 proved, 1 confirmed (unproven), 0 detected candidates, 1 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [MEDIUM] settle pushes ETH to the royalty recipient and creator; if either reverts, the winning bid is locked forever  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** callback_liveness | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/AuctionHouse.sol` lines 114-135, `settle`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; proof passed

settle sets settled = true and then requires both calls to succeed, reverting the whole settle. A creator who sets a reverting royaltyRecipient (or is a contract that rejects ETH) makes settle revert permanently. The highest bidder's ETH is not in pendingReturns, so it can never be withdrawn and the auction can never close.

**Impact:** Permanent lock of the winning bid.

**Exploit sketch:**

1. Creator sets royaltyRecipient = reverting contract
1. Bob wins with 10 ETH
1. settle reverts; Bob cannot withdraw

Numeric example: 10 ETH stuck (test_exploit_HS001).

**Remediation:** Credit creator/royalty to pendingReturns (pull) and never block settlement on recipient behaviour.

### [MEDIUM] auctionId is first-come: anyone can pre-create an id and become its creator, receiving the bids  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/AuctionHouse.sol` lines 62-86, `createAuction, createAuctionWithParams`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; proof passed

auctionId is caller-chosen with no link to the caller or an item. An attacker front-runs the seller's createAuction with the same id (e.g. the NFT id), the seller's call reverts AuctionExists, and bidders who bid on that id pay the attacker on settle. Ids can also be squatted to block sellers.

**Impact:** Proceeds stolen from bidders expecting the real seller; DoS of ids.

**Exploit sketch:**

1. Eve createAuction(42)
1. Seller createAuction(42) reverts
1. Bob bids 5 ETH on 42; settle pays Eve

Numeric example: test_exploit_HS002.

**Remediation:** Use an internal counter or key auctions by (nft, id) with ownership checks.

### [LOW] Zero-value bids are accepted when reserve is 0 and the 5% increment rounds to 0 for small bids, so equal bids can displace the leader  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/AuctionHouse.sol` lines 88-103, `bid`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

With reservePrice 0, a 0-wei bid sets highestBidder while highestBid stays 0, so the next bid goes through the first-bid branch again and any 0-wei bid replaces the leader. For highestBid < 20 wei, highestBid * 500 / 10000 == 0 and an equal bid wins.

**Impact:** Leader displacement without a higher bid in edge cases.

**Exploit sketch:**

1. bob bids 0, eve bids 0 -> eve leads
1. bob 19 wei, eve 19 wei -> eve leads

Numeric example: test_exploit_HS003.

**Remediation:** Require msg.value > 0 and minBid > highestBid (round up).

## 2. Confirmed (Unproven)

### [HIGH] No item is escrowed or delivered: the creator receives the winning bid while the winner receives nothing on-chain  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/AuctionHouse.sol` lines 66-135, `createAuctionWithParams, settle`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; no proof

The contract implements INFTAuction but never takes custody of an NFT (no token address/id in the Auction struct, no transferFrom on create, no transfer to the winner on settle). settle only pays the creator and royalty recipient. Winners rely entirely on the creator's off-chain goodwill.

**Impact:** Bidders lose their winning bids without receiving the item.

**Remediation:** Store NFT contract and id, transfer the NFT into escrow on create and to the winner on settle.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### [LOW] No auction-end extension on late bids (sniping)  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** design_tradeoff | **Proof:** none
- **Location:** `src/AuctionHouse.sol` lines 88-103, `bid`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-2). Both sustained/escalated; no proof

Bids in the last second do not extend endTime, enabling sniping and lower clearing prices.

**Impact:** Lower proceeds for creators.

**Remediation:** Extend endTime when a bid arrives near the end.

## 5. Discarded

### [LOW] Reentrancy in withdraw/settle  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/AuctionHouse.sol` lines 105-135, `withdraw, settle`
- **DA chain:** ATTACK invalidated (-8) / VERIFY invalidated (-8). Both DA phases invalidated.

External ETH calls.

**Dismissal reason:** nonReentrant on bid/withdraw/settle and state updated before calls.

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: only Low `timestamp` x4 (auction timing): benign. Informational items. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `AuctionHouse` (src/AuctionHouse.sol): English ETH auctions keyed by caller-chosen auctionId, 5% minimum increment, reserve price, optional royalty, pull refunds for outbid bidders, push payout to creator/royalty on settle.

**Key invariants:**

- INV-001: Each new highest bid exceeds the previous by >= 5%.
- INV-002: After the end, the winning bid reaches creator/royalty and the winner receives the auctioned item; no ETH is stuck.
- INV-003: Only the owner of the item can open its auction.
- INV-004: Outbid bidders can always withdraw.

**Trust assumptions:**

- creators untrusted counterparties
- bidders untrusted
- royaltyRecipient chosen by creator

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | callback_liveness | high | Push payouts in settle; reverting recipient locks the winning bid |
| HS-002 | access_control | medium | auctionId squatting / no item ownership |
| HS-003 | math_rounding | low | Zero bids and zero increments for tiny bids |
| HS-004 | state_machine | high | No NFT/item escrow or delivery: winner pays and receives nothing |
| HS-005 | economic_differential | low | No anti-sniping extension |
| HS-006 | callback_liveness | low | Reentrancy in withdraw/settle |
