# 🔐 contract-auditor — case-009

`AuctionHouse.sol` · `interfaces/INFTAuction.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | High | Auction Winner Receives No Asset, Creator Takes The Bid |
| 2 | Medium | Reverting Creator Or Royalty Recipient Locks Winning Bid Forever |
| 3 | Low | Zero-Reserve Auctions Let Zero Bids Replace The Leader |
| 4 | Low | Auction Ids Can Be Squatted Or Front-Run |
| 5 | Info | Minimum Increment Rounds To Zero For Tiny Bids |
| 6 | Info | Bid History Arrays Grow Without Bound |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| AuctionHouse.sol | 5 / 5 | DFS by Agent 1 (auctions) |

---

## [High] 1. Auction Winner Receives No Asset, Creator Takes The Bid

> `AuctionHouse.createAuctionWithParams(id, ...)` (no NFT deposited)
>   → `bid(id)` → `settle(id)`
>     → `a.creator.call{value: proceeds}` → **winner pays, gets nothing**

`AuctionHouse.settle` · guard: **none**

**Precondition** — anyone creates an auction for any id

**Impact** — the winning bidder loses their full bid; creators can sell items they never own

**Description** — auctions record no NFT contract or token id, nothing is escrowed at creation (L66-86), and `settle` (L114-135) only pays the creator and royalty recipient without transferring anything to `highestBidder`.

**Assumptions** — assumes this NFT auction (`INFTAuction`) is meant to deliver an NFT on-chain.

```diff
+        IERC721(a.nft).transferFrom(msg.sender, address(this), a.tokenId); // in create
...
+        IERC721(a.nft).transferFrom(address(this), a.highestBidder, a.tokenId); // in settle
```

---

## [Medium] 2. Reverting Creator Or Royalty Recipient Locks Winning Bid Forever

> `AuctionHouse.settle(id)`
>   → `a.royaltyRecipient.call{value: royalty}` / `a.creator.call{value: proceeds}` → **revert TransferFailed**
>     → `a.settled` rolled back → **highest bid never paid out or refunded**

`AuctionHouse.settle` · guard: **nonReentrant**

**Precondition** — creator or royalty recipient is a contract that rejects ETH (creator chooses both)

**Impact** — the winner's ETH is stuck permanently; there is no refund path for the highest bidder

**Description** — `settle` pushes ETH to both parties (L126-132) and reverts the whole settlement when either call fails, instead of crediting `pendingReturns`.

**Assumptions** — requires a rejecting recipient; trivial for a griefing creator.

```diff
-            (bool rok,) = a.royaltyRecipient.call{value: royalty}("");
-            if (!rok) revert TransferFailed();
+            pendingReturns[a.royaltyRecipient] += royalty;
+            pendingReturns[a.creator] += proceeds;
```

---

## [Low] 3. Zero-Reserve Auctions Let Zero Bids Replace The Leader

> `AuctionHouse.bid{value: 0}(id)` (reservePrice 0, highestBid 0)
>   → `highestBid == 0` branch → `msg.value >= 0` → **any later zero bid becomes leader**

`AuctionHouse.bid` · guard: **BelowReserve**

**Precondition** — auction created via `createAuction` (reserve 0)

**Impact** — auctions can be "won" for 0 ETH, and the minimum-increment rule never starts while `highestBid` is 0

**Description** — the first-bid branch (L91-92) is taken whenever `highestBid == 0`, and zero-value bids keep it at 0.

---

## [Low] 4. Auction Ids Can Be Squatted Or Front-Run

> `Attacker.createAuction(victimId, 1)`
>   → `auctions[victimId].endTime != 0` → victim's create **reverts AuctionExists**

`AuctionHouse.createAuctionWithParams` · guard: **AuctionExists**

**Precondition** — victim's id is predictable or visible in the mempool

**Impact** — a creator is blocked from their id, and bidders targeting that id bid into the attacker's auction

**Description** — ids are caller-chosen and first-come (L73) with no binding to the creator or asset.

---

## [Informational] 5. Minimum Increment Rounds To Zero For Tiny Bids

> `AuctionHouse.bid()` with `highestBid < 20 wei`
>   → `highestBid * 500 / 10000 = 0` → **equal bid outbids**

`AuctionHouse.bid` · guard: **BelowMinIncrement**

**Precondition** — none (code concern)

**Impact** — wei-scale bids can be matched rather than exceeded

**Description** — the increment (L94) rounds down.

---

## [Informational] 6. Bid History Arrays Grow Without Bound

> `AuctionHouse.bid()` → `_bidders[id].push` / `_bidAmounts[id].push`
>   → `getBidHistory()` → **gas grows with every bid**

`AuctionHouse.getBidHistory` · guard: **none**

**Precondition** — none (code concern)

**Impact** — the view may exceed RPC gas limits on busy auctions

**Description** — history is appended on every bid (L98-99) and returned in full (L137-140).
