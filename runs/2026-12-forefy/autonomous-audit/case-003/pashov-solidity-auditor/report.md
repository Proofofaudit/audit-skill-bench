# 🔐 Security Review — autonomous-audit-case-003

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/BondMarket.sol` · `./src/BondToken.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[85] **1. purchase rounds the unit price down before it multiplies by amount**

`BondMarket.purchase` · Confidence: 85

**Description**
A buyer pays ep * amount where ep is already truncated, so with price 1 and discountBps 1 the price is 0 and the buyer mints the full capacity for free.

**Fix**

```diff
-        uint256 ep = m.price * (10000 - m.discountBps) / 10000;
-        require(msg.value >= ep * amount, "insufficient payment");
+        uint256 cost = (m.price * amount * (10000 - m.discountBps) + 9999) / 10000;
+        require(msg.value >= cost, "insufficient payment");
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [85] | purchase rounds the unit price down before it multiplies by amount |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **purchase keeps any overpayment** — `BondMarket.purchase` — Code smells: msg.value >= cost; the excess is added to proceeds and not refunded — A buyer who sends more ETH than the cost loses the excess to the issuer. This is a buyer mistake, so the impact is limited.
- **Bond holders have no path to redeem, and the issuer takes all proceeds** — `BondToken.setRedeemable` — Code smells: BondMarket is the Ownable owner but never calls setRedeemable or burn; no redeem function exists; withdraw sends all proceeds to the issuer — Buyers pay ETH for bond tokens that no function redeems, while the market owner settles and withdraws at any time. The intended repayment flow is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
