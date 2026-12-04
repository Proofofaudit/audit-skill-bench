# Security Review — AuctionHouse

**Scope:** 2 files, 1 contract (AuctionHouse.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 0 High · 2 Medium · 2 Low · 1 Info

`AuctionHouse` runs English auctions for native ETH: a creator opens an auction by id, bidders bid with a 5% minimum increment, outbid amounts move to `pendingReturns` (pull-withdraw), and after `endTime` `settle` pays the winning bid to the creator minus an optional royalty. Tracked value: `pendingReturns` plus the live `highestBid` per auction. ETH in equals ETH out (refunds + winning bid), so the pooled accounting is sound; the issues are that no asset backs the sale and settlement uses push payments.

## Systemic observations

Despite the `INFTAuction` name, no NFT (or any asset) is ever escrowed or transferred, and `settle` pays out with push `call`s that a hostile recipient can revert.

## M-1. No asset is escrowed; a creator collects the winning bid and delivers nothing

**Description:**

`createAuction`/`createAuctionWithParams` (AuctionHouse.sol:62-85) are permissionless, take an arbitrary `auctionId`, and record only auction parameters — no NFT id, no `transferFrom` of any token into escrow. `settle` sends the winning bid to the creator but transfers no asset to the winner. A creator can open an auction for nothing, collect the highest bid on `settle`, and the winner receives nothing in return.

Attack path: 1. Attacker calls `createAuction(id, duration)` as creator. 2. A victim bids and wins. 3. Attacker (or anyone) calls `settle`; the winning bid goes to the attacker-creator; the winner gets no asset.

Impact: winners lose their bid for no asset. Medium (depends on bidders treating the auction as backed). Victim: the winning bidder.

**Recommended Mitigation:**

Escrow the auctioned NFT/asset on `createAuction` (pull via `transferFrom`) and transfer it to the winner in `settle`.

**Fix review:**

## M-2. `settle` push-pays the creator and royalty recipient, so a reverting recipient locks the winning bid

**Description:**

`settle` sends ETH to `royaltyRecipient` and `creator` with `call` and reverts the whole settlement if either fails (AuctionHouse.sol:150-160). The winning bid is held as `highestBid`, not in `pendingReturns`, so the winner has no withdraw path. If the creator (or creator-chosen `royaltyRecipient`) is a contract that cannot receive ETH, `settle` can never succeed and the winning bid is permanently stuck.

**Recommended Mitigation:**

Credit proceeds and royalties to `pendingReturns` and let recipients pull them, so one reverting recipient cannot block settlement.

**Fix review:**

## L-1. Zero `reservePrice` permits 0-value bids that bypass the min-increment

**Description:**

With `reservePrice == 0` (the default via `createAuction`), the first bid can be `msg.value == 0`, leaving `highestBid == 0`. The `bid` logic then keeps taking the `highestBid == 0` branch (AuctionHouse.sol:116-121), so the 5% minimum-increment path is never exercised and successive 0 bids can displace the highest bidder.

**Recommended Mitigation:**

Require a non-zero `reservePrice`, or require `msg.value > 0` on the first bid.

**Fix review:**

## L-2. Unbounded bid-history arrays

**Description:**

`_bidders`/`_bidAmounts` grow one entry per bid with no cap (AuctionHouse.sol:123-124); `getBidHistory` returns the full arrays. View-only, but a spammed auction makes the getter gas-heavy.

**Recommended Mitigation:**

Cap or paginate the history, or drop it if unused on-chain.

**Fix review:**

## I-1. `createAuction` id squatting

**Description:**

Because ids are caller-chosen and permissionless, anyone can pre-create an auction at an id another party intended to use, reverting their creation with `AuctionExists`.

**Recommended Mitigation:**

Derive ids from the asset/creator, or scope them per creator.

**Fix review:**

## Unverified leads

- `bid` — self-outbid refunds the bidder's own prior bid into `pendingReturns`; no double-withdraw path found, but worth confirming once an NFT-escrow flow is added.
