# 🔐 Security Review — logic-and-arithmetics-case-006

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/CollateralOracle.sol` · `./src/StableLending.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

_None — this scan raised no findings._

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **StableLending never reads CollateralOracle** — `StableLending.borrow` — Code smells: collateral and debt are compared 1:1 in wei; the oracle price and staleness check are unused; the borrowed ETH is the collateral of other users — The health check ignores the collateral price, so a price fall never makes a position liquidatable. The intended asset pair is unverified.
- **liquidate gives all collateral to the caller and takes no repayment** — `StableLending.liquidate` — Code smells: seized = full collateral; debt is deleted; the liquidator sends no ETH — A liquidator takes 150 collateral for a 100 debt and pays nothing. Today no price input moves a position past the limit, so the trigger is unverified.
- **The borrow limit and the liquidation limit are the same number** — `StableLending.withdrawCollateral` — Code smells: borrow, withdrawCollateral and liquidate all use collateral * 100 / COLLATERAL_FACTOR — A position at the borrow limit is one wei from liquidation once a price input exists. No current path crosses the limit.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
