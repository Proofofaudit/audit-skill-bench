# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - settle pushes ETH to the creator and royalty recipient, so a reverting recipient locks the winning bid forever](#h-01---settle-pushes-eth-to-the-creator-and-royalty-recipient-so-a-reverting-recipient-locks-the-winning-bid-forever) |
| H-02 | [[H-02] - Auctions escrow no item, so the winner pays and receives nothing on-chain](#h-02---auctions-escrow-no-item-so-the-winner-pays-and-receives-nothing-on-chain) |
| L-01 | [[L-01] - Minimum bid increment rounds to zero for small bids, allowing equal re-bids](#l-01---minimum-bid-increment-rounds-to-zero-for-small-bids-allowing-equal-re-bids) |
| L-02 | [[L-02] - Anyone can claim any auctionId first, front-running a creator's intended auction](#l-02---anyone-can-claim-any-auctionid-first-front-running-a-creators-intended-auction) |

The report contains 4 issues, with severity distribution 2 high, 0 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-009`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 20s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - settle pushes ETH to the creator and royalty recipient, so a reverting recipient locks the winning bid forever

settle sends the royalty and proceeds with calls that must succeed, otherwise the whole settle reverts (and a.settled rolls back). The creator chooses royaltyRecipient freely and can be a contract; if either recipient reverts (deliberately or because it cannot receive ETH), settle can never succeed. The winning bid is not in pendingReturns, so the highest bidder's ETH is locked in the contract with no refund path.

### Severity

- **Impact**: High: The winning bidder's ETH is permanently locked.
- **Likelihood**: Medium: Requires a creator-chosen recipient that reverts, which a malicious creator controls.
- **Source nodes**: `dynamic:threat:settlement:push-payment-lock`
- **Location**: `AuctionHouse.sol` lines 114-135, `settle`

### Proof of Concept

1. Creator creates an auction with royaltyRecipient = a contract whose receive() reverts.
2. Bidder wins with 10 ETH.
3. settle always reverts; Bidder cannot withdraw the 10 ETH.

### Remediation

Credit creator and royalty amounts to pendingReturns (pull payments) instead of pushing ETH in settle.

## [H-02] - Auctions escrow no item, so the winner pays and receives nothing on-chain

createAuctionWithParams records only an arbitrary auctionId and duration; no NFT or asset is transferred into the contract, and settle only pays the creator. Any account can create an auction and collect the highest bid without delivering anything.

### Severity

- **Impact**: High: Winning bidders lose their ETH with no enforceable delivery.
- **Likelihood**: Medium: Any account can create auctions; bidders rely on the contract to deliver.
- **Source nodes**: `dynamic:threat:asset:no-escrowed-item`
- **Location**: `AuctionHouse.sol` lines 62-86, 114-135, `createAuctionWithParams, settle`

### Proof of Concept

1. Creator creates auction 1 without depositing an NFT.
2. Bidder wins with 5 ETH; settle pays 5 ETH to Creator; Bidder receives nothing.

### Remediation

Escrow the NFT (token address and id) at creation and transfer it to the winner in settle.

## [L-01] - Minimum bid increment rounds to zero for small bids, allowing equal re-bids

minBid is `highestBid + highestBid * 500 / 10000`. For highestBid below 20 wei the increment is 0, so a new bidder can take the lead with an equal bid. With reservePrice 0 a first bid of 0 also leaves highestBid at 0, so the reserve branch is used again and later bidders can displace it with 0.

### Severity

- **Impact**: Low: Bid ordering rule is violated only at dust values.
- **Likelihood**: Medium: Auctions created with createAuction have reservePrice 0.
- **Source nodes**: `dynamic:threat:bidding:increment-rounds-to-zero`
- **Location**: `AuctionHouse.sol` lines 91-96, `bid`

### Proof of Concept

1. Auction with reserve 0; Alice bids 10 wei.
2. Bob bids 10 wei: minBid = 10 + 0 and Bob becomes highest bidder.

### Remediation

Require a strictly greater bid and round the increment up (minimum 1 wei); require a non-zero first bid.

## [L-02] - Anyone can claim any auctionId first, front-running a creator's intended auction

auctionId is supplied by the caller and auctions are open to anyone. An attacker who sees a pending createAuction can create the same id first with its own parameters (creator, royalty recipient, duration), so bidders who target that id pay the attacker.

### Severity

- **Impact**: Medium: Bids meant for the real seller go to the attacker.
- **Likelihood**: Low: Requires bidders to identify auctions by id only and an attacker to front-run creation.
- **Source nodes**: `dynamic:threat:ids:auction-id-squatting`
- **Location**: `AuctionHouse.sol` lines 62-86, `createAuction, createAuctionWithParams`

### Proof of Concept

1. Seller submits createAuction(42, 1 days).
2. Attacker front-runs createAuction(42, 1 days); Seller's call reverts with AuctionExists.
3. Bidders bidding on 42 pay the attacker at settle.

### Remediation

Assign auction ids with a counter or derive them from msg.sender.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| No auction extension for last-second bids | `spec-gated` | Anti-sniping is a product choice; no spec requires it. |

## Goal search coverage

- `dynamic:threat:settlement:push-payment-lock`: 1 finding (promoted)
- `dynamic:threat:asset:no-escrowed-item`: 1 finding (promoted)
- `dynamic:threat:bidding:increment-rounds-to-zero`: 1 finding (promoted)
- `dynamic:threat:ids:auction-id-squatting`: 1 finding (promoted)
- `dynamic:threat:timing:no-anti-sniping`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
