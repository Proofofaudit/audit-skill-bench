# ZeroSkills report: logic-and-arithmetics case-009

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/AuctionHouse.sol`, `src/interfaces/INFTAuction.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Auction` struct writes via storage refs, `pendingReturns`, per-auction arrays. |
| symmetry-sniper | PASS | Pairs: `bid`/`withdraw`, `bid`/`settle`, `createAuction`/`createAuctionWithParams`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

All writes use `Auction storage a`; no memory copies or lost writes. `pendingReturns` is credited before the new bid overwrites `highestBid`. No assembly or proxy.

## Findings

### [M-1] `settle` pushes ETH to the creator and royalty recipient, so either can block settlement and lock the winning bid (symmetry-sniper, withdraw/settle diff)

- File: `AuctionHouse.sol`, lines 114-135, function `settle`
- Outbid funds use the pull pattern (`pendingReturns` + `withdraw`), but settlement pushes ETH with `call` and reverts the whole settlement on failure. The creator chooses `royaltyRecipient` freely.
- Exploit: a creator sets `royaltyRecipient` to a contract that reverts (or the creator is a contract that reverts on receive). After the auction ends, `settle` always reverts. The winner's bid stays in the contract with no refund path, because the winner never gets `pendingReturns` credit.
- Impact: winning bids permanently locked.
- Fix: credit creator and royalty to `pendingReturns` instead of pushing.

### [M-2] Auction ids are first-come and unrestricted, so anyone can squat or pre-empt an id (symmetry-sniper)

- File: `AuctionHouse.sol`, lines 62-86, functions `createAuction`, `createAuctionWithParams`
- Any caller can create an auction for any `auctionId`, including an id meant for a specific NFT, and becomes its `creator` and proceeds recipient. A front-runner who sees a creator's transaction takes the id, and bidders who bid on that id pay the squatter.
- Fix: derive ids internally (counter) or bind them to the caller / the asset owner.

### [L-1] With `reservePrice == 0`, zero-value bids keep `highestBid == 0` and the minimum-increment rule never applies

- File: `AuctionHouse.sol`, lines 88-103, function `bid`
- A 0-wei bid sets `highestBidder` while `highestBid` stays 0, so the next bid is again treated as the first bid; the winner can be whoever bids 0 last.

### [L-2] Minimum increment rounds to zero for small bids

- File: `AuctionHouse.sol`, line 94
- `highestBid * 500 / 10000` is 0 for bids under 20 wei, letting equal bids outbid.
