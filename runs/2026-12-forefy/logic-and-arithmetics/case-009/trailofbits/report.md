# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-009

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | AuctionHouse.createAuction, createAuctionWithParams, bid (payable), withdraw, settle |
| Role-restricted | none used (owner is set but no function uses onlyOwner) |
| Restricted (review required) | settle: pushes ETH to creator-chosen addresses; a revert there locks the auction |
| Contract-only | none |

## Step 1: Slither (8 results, 100 detectors, 2 contracts)

Triage: low-level calls (informational, checked), reentrancy (FP, nonReentrant and pull pattern for refunds), timestamp comparisons (intended), unused owner/onlyOwner (informational), solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token; no NFT is escrowed or transferred, although the interface is INFTAuction. Native ETH bids.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: auctions[id] written by whoever creates the id first; pendingReturns written by bid, cleared by withdraw.

## Step 4: Security properties

- Each new bid exceeds the previous by >= 5%: violated for highest bids below 20 wei (increment rounds to 0) and for 0-value bids at reserve 0.
- After endTime the winning bid is paid out and the auction closes: violated if the royalty recipient or creator reverts (auction cannot settle, funds stuck).
- The winner receives the auctioned item: no item is escrowed or transferred.
- Outbid bidders can always withdraw: holds (pull pattern).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: auction ids are global and first-come, so ids can be squatted; no anti-sniping extension. No oracle or signatures.

## Dimensional analysis

dimensional-analysis (inline): highestBid D18{ETH}, MIN_BID_INCREMENT_BPS and royaltyBps {bps}; minBid = bid + bid*500/10000 D18{ETH} (consistent). Rounding truncates the increment and the royalty (in the creator's favour).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| M-01 | Medium | A reverting royalty recipient or creator blocks settlement and locks the winning bid | src/AuctionHouse.sol:114-135 (`settle`) |
| L-01 | Low | Auction ids are first-come and can be squatted or front-run | src/AuctionHouse.sol:62-86 (`createAuction, createAuctionWithParams`) |
| L-02 | Low | Minimum increment rounds to zero for small bids; zero-value bids allowed at reserve 0 | src/AuctionHouse.sol:88-103 (`bid`) |
| L-03 | Low | No item is escrowed or delivered to the winner | src/AuctionHouse.sol:62-135 (`createAuctionWithParams, settle`) |
| I-01 | Informational | Unbounded bid history arrays and no anti-sniping extension | src/AuctionHouse.sol:98-99, 137-140 (`bid, getBidHistory`) |

### M-01: A reverting royalty recipient or creator blocks settlement and locks the winning bid

Severity: Medium. Location: src/AuctionHouse.sol:114-135, `settle`.

settle pushes ETH to royaltyRecipient and creator and reverts on failure. Both are chosen by the creator; if either is a contract that rejects ETH (deliberately or by mistake), settle always reverts. The highest bid is not in pendingReturns, so the winner's ETH is locked forever.

Recommendation: Credit royalty and proceeds to pendingReturns (pull payments) instead of pushing.

### L-01: Auction ids are first-come and can be squatted or front-run

Severity: Low. Location: src/AuctionHouse.sol:62-86, `createAuction, createAuctionWithParams`.

Anyone can create an auction for any auctionId. An attacker can front-run a creator's transaction with the same id (and their own royalty recipient), so bidders who target that id pay the attacker.

Recommendation: Assign ids with a counter or key auctions by (creator, id).

### L-02: Minimum increment rounds to zero for small bids; zero-value bids allowed at reserve 0

Severity: Low. Location: src/AuctionHouse.sol:88-103, `bid`.

highestBid * 500 / 10000 is 0 when highestBid < 20 wei, so equal bids replace the leader. With reservePrice 0 a 0-wei bid is accepted and leaves highestBid at 0, so the next bidder is again checked only against the reserve and can also bid 0.

Recommendation: Require msg.value > highestBid and a non-zero minimum bid.

### L-03: No item is escrowed or delivered to the winner

Severity: Low. Location: src/AuctionHouse.sol:62-135, `createAuctionWithParams, settle`.

Despite INFTAuction, the contract never takes custody of an NFT or transfers one at settlement; the winner pays the creator and receives nothing on-chain.

Recommendation: Escrow the NFT at creation and transfer it to the winner in settle.

### I-01: Unbounded bid history arrays and no anti-sniping extension

Severity: Informational. Location: src/AuctionHouse.sol:98-99, 137-140, `bid, getBidHistory`.

Every bid is pushed to storage arrays (gas cost grows; getBidHistory can exceed RPC limits), and bids in the last block cannot be answered.

Recommendation: Emit events instead of storing history; extend endTime on late bids.

## fp-check: FALSE POSITIVE

- Reentrancy in withdraw/settle: nonReentrant and pendingReturns zeroed before the call.
- Overwriting an existing auction: blocked by the endTime != 0 check.

## fp-check summary

5 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Medium] M-01: Credit royalty and proceeds to pendingReturns (pull payments) instead of pushing.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
