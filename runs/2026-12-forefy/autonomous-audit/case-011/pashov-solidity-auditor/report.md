# 🔐 Security Review — autonomous-audit-case-011

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/MerkleLib.sol` · `./src/VestedAirdrop.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[60] **1. claim records the payout even when the token transfer returns false**

`VestedAirdrop.claim` · Confidence: 60

**Description**
With a token that returns false, claim marks the amount as claimed and the claimer gets no tokens.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| | | **Below Confidence Threshold** |
| 1 | [60] | claim records the payout even when the token transfer returns false |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The claim leaf does not include the window id** — `MerkleLib.leafHash` — Code smells: doubleLeafHash with windowId exists but is unused; the leaf has no domain separation and no double hash — A proof for one window is valid in every window whose tree holds the same account and amount. It is unverified whether roots are reused.
- **claim never checks the window totalAllocation** — `VestedAirdrop.claim` — Code smells: w.claimed can pass w.totalAllocation; all windows share one token balance; revokeWindow underflows when claimed > totalAllocation — A window whose tree sums to more than totalAllocation pays from tokens of other windows, and revokeWindow then reverts. It needs an admin configuration error.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
