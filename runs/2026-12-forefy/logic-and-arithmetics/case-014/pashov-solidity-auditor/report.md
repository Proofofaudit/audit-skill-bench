# 🔐 Security Review — logic-and-arithmetics-case-014

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/Governance.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. castVote reads the current balance, so one token balance votes many times**

`Governance.castVote` · Confidence: 95

**Description**
A holder votes, moves the tokens to a second address and votes again, because castVote ignores snapshotBlock, so the holder alone reaches QUORUM and passes a proposal.

**Fix**

```diff
-        uint256 weight = token.balanceOf(msg.sender);
+        uint256 weight = token.getPastVotes(msg.sender, p.snapshotBlock);
```

---

[90] **2. execute runs a proposal that was never queued, so the timelock is skipped**

`Governance.execute` · Confidence: 90

**Description**
Any caller calls execute right after votingEnd without queue, because the timelock check runs only when executionTime is set.

**Fix**

```diff
-        if (executionTime[proposalId] > 0) {
-            require(block.timestamp >= executionTime[proposalId], "timelock active");
-        }
+        require(executionTime[proposalId] > 0, "not queued");
+        require(block.timestamp >= executionTime[proposalId], "timelock active");
```

---

[85] **3. execute does not check canceled**

`Governance.execute` · Confidence: 85

**Description**
Any caller executes a proposal that the proposer or owner canceled, because execute never reads p.canceled.

**Fix**

```diff
         require(!p.executed, "already executed");
+        require(!p.canceled, "canceled");
```

---

[70] **4. castVote accepts votes before votingStart**

`Governance.castVote` · Confidence: 70

**Description**
A voter votes in the same block as propose, because castVote never checks votingStart, so the voting delay has no effect.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | castVote reads the current balance, so one token balance votes many times |
| 2 | [90] | execute runs a proposal that was never queued, so the timelock is skipped |
| 3 | [85] | execute does not check canceled |
| | | **Below Confidence Threshold** |
| 4 | [70] | castVote accepts votes before votingStart |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **queue can run many times and moves the execution time** — `Governance.queue` — Code smells: queue has no already-queued check and overwrites executionTime — Any caller re-queues a passed proposal to push its execution time 2 days later each time. The griefing cost is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
