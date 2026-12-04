# 🔐 Security Review — case-08 (Vesting, linear)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[60] **1. Vesting amount is computed from the live token balance, so a transfer changes the schedule**

`Vesting.vestedAmount` · Confidence: 60

**Description**
vestedAmount reads token.balanceOf(address(this)) each call, so anyone who sends extra tokens to the contract raises the amount the beneficiary can release beyond the intended allocation.

---

### Analysis

- **Math / invariant:** the linear schedule is sound. Because `vestedAmount` adds `released` back to the current balance, `totalBalance` stays equal to the original deposit across releases, so `vestedAmount` is monotonic in time and `releasableAmount = vestedAmount - released` never underflows on the normal path.
- **Boundary:** the division branch runs only while `block.timestamp < start + duration`; when `duration == 0` that branch is unreachable because `block.timestamp >= cliff >= start`, so there is no divide-by-zero.
- **Accounting dependence (reported):** reading the live balance means a direct token transfer into the contract inflates the vested amount. This only ever increases what the fixed beneficiary receives, so it is a deviation from a fixed-allocation design rather than third-party theft; it stays below the threshold as description-only.
- **Access:** `release` is permissionless but always pays the stored `beneficiary`, so a third-party caller cannot redirect funds.

---

## Leads

- **Constructor does not validate start, cliff, or duration** — `Vesting.constructor` · Code smells: only the beneficiary is checked for zero. A zero or very large `duration`, or a `start` far in the past or future, produces a schedule the deployer may not intend. We did not find a path where an unprivileged actor profits, so this is a configuration risk for the deployer to confirm.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
