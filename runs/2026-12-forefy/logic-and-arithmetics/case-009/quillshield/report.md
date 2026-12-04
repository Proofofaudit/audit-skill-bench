# QuillShield BSA Audit — logic-and-arithmetics case-009

Scope: `AuctionHouse.sol`, `interfaces/INFTAuction.sol`
Layers used: state-invariant, DoS-griefing (push payments), input-arithmetic, semantic-guard, reentrancy (guarded, CEI respected), external-call. Oracle, proxy, signature: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: AuctionHouse
Type: NFT marketplace (English auction, ETH bids) -> ETE Yes, ACTE Yes, SITE Lite
States: per auction {active, ended, settled}
Key Invariants:
  - contract balance == Σ pendingReturns + Σ highestBid of unsettled auctions
  - each new bid >= previous * 1.05 (or >= reserve)
  - winner receives the auctioned item; seller receives highestBid - royalty
Privileged Roles: owner (unused); creator per auction
Value Entry/Exit Points: bid (in); withdraw, settle (out)
```

## Findings

### [F-1] Push payments in `settle`: a reverting royalty recipient or creator locks the winning bid forever
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: AuctionHouse.sol#L114-L135, settle()
Root Cause: `settle` sends ETH to `royaltyRecipient` and `creator` and reverts on failure. `royaltyRecipient` is an arbitrary creator-chosen address; a contract without `receive` (or a malicious one) makes `settle` revert every time. There is no fallback/pull path, and the highest bidder cannot withdraw.
Exploit: 1. Creator sets `royaltyRecipient` to a contract that reverts. 2. Bidders bid. 3. `settle` always reverts; the winning bid is stuck.
Impact: Winning bidder's ETH permanently locked.
Fix: credit `pendingReturns[recipient]` instead of pushing.

### [F-2] No item escrow: auctions transfer nothing to the winner and any `auctionId` can be squatted
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: AuctionHouse.sol#L62-L86 createAuctionWithParams(); #L114-L135 settle()
Root Cause: `createAuctionWithParams` is permissionless and takes no NFT; `settle` pays the creator but delivers nothing to `highestBidder`. Ids are caller-chosen, so an attacker front-runs a seller's `createAuction(id, ...)` and becomes the creator of that id (receiving the proceeds).
Impact: Winners pay for nothing enforceable; auction ids can be hijacked.
Fix: escrow the NFT on creation (`transferFrom(seller, this, tokenId)`), derive ids from `(nft, tokenId)` or a counter, transfer the NFT on settle.

### [F-3] Minimum increment rounds to zero and zero-reserve auctions accept 0-wei bids
Severity: Low  |  Confidence: 20%
Location: AuctionHouse.sol#L91-L96, bid()
Root Cause: `highestBid * 500 / 10000 == 0` for `highestBid < 20` wei, so equal bids outbid; with `reservePrice == 0` and `highestBid == 0`, a 0-wei bid replaces the leader repeatedly.
Fix: require `msg.value > 0` and round the increment up.

### [F-4] No anti-sniping extension; creator can shill-bid
Severity: Low  |  Confidence: 15%
Location: AuctionHouse.sol#L88-L103
Root Cause: Fixed `endTime`; creator not barred from bidding.
Fix: extend on late bids; forbid creator bids.

### [F-5] Unbounded bid history arrays
Severity: Info  |  Confidence: 10%
Location: AuctionHouse.sol#L98-L99, #L137-L140

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Push payment DoS in settle | Medium |
| F-2 | No item escrow / id squatting | Medium |
| F-3 | Zero increment / zero bids | Low |
| F-4 | No anti-sniping / shill bids | Low |
| F-5 | Unbounded history | Info |

No Critical/High findings, so no PoC generated (per skill rules).
