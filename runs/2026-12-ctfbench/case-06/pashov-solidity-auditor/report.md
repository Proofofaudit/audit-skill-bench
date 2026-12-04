# 🔐 Security Review — case-06 (Voting)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[72] **1. Voting power is read live, so one token holder votes many times across addresses**

`Voting.vote` · Confidence: 72

**Description**
vote reads votingPower at call time and marks only msg.sender as voted, so a holder votes, moves the same tokens to a fresh address, and votes again to reach quorum with one balance.

---

### Analysis

- **Economic / invariant:** `vote` reads `votingPowerContract.votingPower(msg.sender)` at the moment of the call and has no snapshot block. `hasVoted` only blocks the same address from voting twice. If voting power tracks a transferable token balance, one holder votes from address A, transfers the tokens to address B, and votes again, so the same economic weight counts many times toward `quorumVotes`. This completes the quorum cheaply and then anyone calls `executeProposal`. The confidence sits below the threshold because the exploit depends on the external `IVotingPower` contract tracking a transferable balance, which is out of scope — hence a description without a fix.
- **Execution-trace:** `executeProposal` calls `proposalTarget.call(proposalData)` once, after the quorum check, with the target and data fixed at construction and `executed` set before the call. The call target is not attacker-controlled after deployment, so the arbitrary-call power is the intended governance action, not a separate bug.
- **Access / boundary:** the constructor rejects zero target and zero voting-power addresses; the `executed` flag prevents replay.

---

## Leads

- **Governance executes an arbitrary low-level call** — `Voting.executeProposal` · Code smells: `proposalTarget.call(proposalData)` runs attacker-irrelevant but unbounded calldata once quorum is met. The target and data are fixed at construction, so this is by design, but any value or approval the contract holds is reachable through that call. We flag it for the deployer to confirm the committed target and data are safe.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
