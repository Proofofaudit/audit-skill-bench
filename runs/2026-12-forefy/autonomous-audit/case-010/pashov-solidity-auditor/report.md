# 🔐 Security Review — autonomous-audit-case-010

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/MintPass.sol` · `./src/NFTMinter.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

_None — this scan raised no findings._

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **Buyers pay ETH for mint passes that NFTMinter never accepts** — `MintPass.purchase` — Code smells: NFTMinter never reads MintPass; minter can burnFrom any holder without allowance — A buyer pays 0.01 ETH per pass and gets no mint right, and the minter burns passes of any holder. The intended pass flow is unverified.
- **_safeMint calls the receiver inside the mint loop** — `NFTMinter._mintChecked` — Code smells: onERC721Received runs before the event is emitted; the event computes startId from totalMinted after a possible re-entry — A receiver contract re-enters publicMint, so the outer WhitelistMinted or PublicMinted event reports a wrong startId. Counters are updated first, so no extra mint is proven.
- **The wallet cap counts addresses, not people** — `NFTMinter.publicMint` — Code smells: MAX_PER_WALLET is keyed by msg.sender only — One buyer mints past MAX_PER_WALLET with many addresses in the public sale. This is a known limit of address caps, so the impact is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
