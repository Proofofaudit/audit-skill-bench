# scv-scan report: logic-and-arithmetics case-009

Scope: `src/AuctionHouse.sol`, `src/interfaces/INFTAuction.sol` (pragma ^0.8.0).

### DoS with Unexpected Revert: push payments in settle can lock the winning bid

**File:** `AuctionHouse.sol` L114-L135
**Severity:** Medium

**Description:** `settle` pushes ETH to `royaltyRecipient` and `creator` and reverts if either call fails. A creator-chosen royalty recipient (or creator contract) that rejects ETH makes `settle` revert every time, and `a.settled` is rolled back. The winning bid stays locked in the contract, and the winner cannot withdraw it because it was never moved to `pendingReturns`.

**Code:**
```solidity
(bool rok,) = a.royaltyRecipient.call{value: royalty}("");
if (!rok) revert TransferFailed();
```

**Recommendation:** Credit royalty and proceeds to `pendingReturns` (pull payments) instead of pushing.

### Lack of Precision: minimum bid increment rounds to zero for small bids

**File:** `AuctionHouse.sol` L91-L96
**Severity:** Low

**Description:** `highestBid * 500 / 10000` is 0 when `highestBid < 20` wei. With a zero reserve, the first bid can be 0 wei, and later bidders can then match or barely exceed it. A 0-value "highest bid" also leaves `highestBid == 0`, so the reserve branch is applied again and a new 0 bid replaces the leader.

**Recommendation:** Require `msg.value > 0` and `minBid > highestBid` (round the increment up).

### Insufficient Access Control: auction IDs can be squatted, and the auction has no asset custody

**File:** `AuctionHouse.sol` L62-L86, L114-L135
**Severity:** Medium

**Description:** Anyone can create an auction for any `auctionId` (for example a token ID) before its real owner, with any duration and royalty recipient. No NFT is escrowed or transferred, so `settle` pays the creator while the winner receives nothing on-chain. Bidders have no guarantee that the creator owns the auctioned item. `duration == 0` creates an auction that has already ended.

**Recommendation:** Escrow the NFT in `createAuction`, derive the auction ID from (collection, tokenId), transfer the NFT to the winner in `settle`, and require `duration > 0`.

### Timestamp dependence / no anti-sniping extension

**File:** `AuctionHouse.sol` L88-L90
**Severity:** Low

**Description:** Bids are accepted until the last second, with no time extension. Validators or last-block bidders can snipe the auction, and block stuffing near `endTime` blocks competing bids.

**Recommendation:** Extend `endTime` when a bid arrives within a short window before the end.

### Unbounded bid history arrays

**File:** `AuctionHouse.sol` L97-L99, L137-L140
**Severity:** Informational

**Description:** Each bid pushes to `_bidders` and `_bidAmounts`, which grow without limit. Only the view `getBidHistory` reads them, and it may run out of gas for off-chain callers.

## Discarded candidates

- Reentrancy in `withdraw`/`settle`: `nonReentrant`, and state is updated before calls.
- `pendingReturns[address(0)] += 0` on the first bid: no value is credited.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 2     |
| Low      | 2     |
| Info     | 1     |
