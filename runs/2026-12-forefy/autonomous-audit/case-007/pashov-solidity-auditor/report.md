# 🔐 Security Review — autonomous-audit-case-007

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/AuctionFactory.sol` · `./src/DutchAuction.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[80] **1. buy refunds ETH before it updates tokensSold**

`DutchAuction.buy` · Confidence: 80

**Description**
A buyer contract re-enters buy from the refund call, because tokensSold is updated after the call, so the buyer passes the sold-out check with stale tokensSold and buys more than tokensForSale.

**Fix**

```diff
         uint256 excess = msg.value - cost;
+        tokensSold += tokenAmount;
         if (excess > 0) {
             (bool ok,) = msg.sender.call{value: excess}("");
             require(ok, "refund failed");
         }
-        tokensSold += tokenAmount;
```

---

[70] **2. buy rounds the cost down, so small buys are free**

`DutchAuction.buy` · Confidence: 70

**Description**
A buyer asks for tokenAmount with tokenAmount * price below 1e18, so cost is 0 and the buyer gets the tokens for no ETH.

---

[65] **3. buy takes ETH even when the token transfer returns false**

`DutchAuction.buy` · Confidence: 65

**Description**
With a token that returns false, for example an unfunded auction, the buyer pays ETH and gets no tokens, because buy ignores the result.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [80] | buy refunds ETH before it updates tokensSold |
| | | **Below Confidence Threshold** |
| 2 | [70] | buy rounds the cost down, so small buys are free |
| 3 | [65] | buy takes ETH even when the token transfer returns false |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **createAuction never moves the tokens for sale into the auction** — `AuctionFactory.createAuction` — Code smells: no transferFrom from the seller; DutchAuction never checks its token balance — Buyers can buy from an auction that holds no tokens. The loss depends on the token and on the unchecked transfer result.
- **The auction never ends, and recovery can run more than once** — `DutchAuction.recoverUnsoldTokens` — Code smells: settled is never written; buy has no end-time check; recoverUnsoldTokens does not update tokensSold — After the seller recovers unsold tokens, buy stays open at reservePrice and recovery can repeat. The harm to a buyer or seller is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
