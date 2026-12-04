# 🔐 Security Review — logic-and-arithmetics-case-009

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/AuctionHouse.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. A reverting creator or royalty recipient locks the winning bid**

`AuctionHouse.settle` · Confidence: 75

**Description**
A creator sets a royaltyRecipient or creator contract that reverts, so settle always reverts and the highest bidder never gets the bid back.

**Fix**

```diff
-            (bool rok,) = a.royaltyRecipient.call{value: royalty}("");
-            if (!rok) revert TransferFailed();
-            (bool cok,) = a.creator.call{value: proceeds}("");
-            if (!cok) revert TransferFailed();
+            pendingReturns[a.royaltyRecipient] += royalty;
+            pendingReturns[a.creator] += proceeds;
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [75] | A reverting creator or royalty recipient locks the winning bid |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The minimum increment rounds to zero for small bids, and zero bids replace each other** — `AuctionHouse.bid` — Code smells: highestBid * 500 / 10000 is 0 below 20 wei; with reservePrice 0, every bid takes the highestBid == 0 branch — A bidder takes the lead with a bid equal to the current one, or with 0 ETH when the reserve is 0. The value at risk is small.
- **Any caller takes an auctionId first** — `AuctionHouse.createAuctionWithParams` — Code smells: auctionId is caller-chosen and not bound to the caller or to an NFT — An attacker front-runs createAuction with the same auctionId and own parameters, so bidders bid into the attacker auction. The link of ids to items is unverified.
- **settle pays the creator but transfers nothing to the winner** — `AuctionHouse.settle` — Code smells: no NFT is escrowed at createAuction and none is sent at settle — The winner pays the creator and gets no on-chain item. The off-chain delivery model is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
