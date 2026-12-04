# 🔐 Security Review — logic-and-arithmetics-case-011

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/GrantScheduler.sol` · `./src/VestingVault.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

_None — this scan raised no findings._

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **GrantScheduler never creates the grant in VestingVault** — `GrantScheduler.markExecuted` — Code smells: markExecuted only flips a flag; no call to VestingVault.createGrant; transferAdmin accepts address(0) with no event — A grant can be marked executed with no matching vault grant, and a zero admin locks the scheduler. The link between the contracts is unverified.
- **accelerate can set a duration at or below the cliff** — `VestingVault.accelerate` — Code smells: createGrant requires duration > cliff; accelerate only requires newDuration < g.duration, so newDuration can be 0 or below cliff — After accelerate, vested stays 0 until the cliff and then jumps to total, which breaks the schedule createGrant enforces. Only the admin triggers it.
- **revokeGrant uses the vested amount at the moment of the call** — `VestingVault.revokeGrant` — Code smells: revokedVested is fixed at revoke time; the beneficiary can claim before the revoke and after it — The beneficiary keeps every token vested before the revoke and the admin gets the rest. No loss beyond the design is proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
