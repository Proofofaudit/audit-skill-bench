# 🔐 Security Review — logic-and-arithmetics-case-019

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/GovernorWithSnapshot.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. Any caller re-queues a passed proposal and resets its timelock**

`GovernorWithSnapshot.queue` · Confidence: 90

**Description**
An attacker calls queue again before queuedAt + timelockDelay, because queue never checks queuedAt, so the proposal never reaches execute.

**Fix**

```diff
         if (p.executed || p.canceled) revert AlreadyExecuted();
+        if (queuedAt[proposalId] != 0) revert AlreadyExecuted();
```

---

[85] **2. execute runs a proposal that was canceled after queue**

`GovernorWithSnapshot.execute` · Confidence: 85

**Description**
Any caller executes a queued proposal after the proposer cancels it, because execute never reads p.canceled.

**Fix**

```diff
         if (p.executed) revert AlreadyExecuted();
+        if (p.canceled) revert AlreadyExecuted();
```

---

[70] **3. propose checks current votes, so borrowed votes pass the threshold**

`GovernorWithSnapshot.propose` · Confidence: 70

**Description**
An attacker borrows and delegates tokens in one transaction and calls propose, because getVotes reads the current balance, so the threshold does not stop spam proposals.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | Any caller re-queues a passed proposal and resets its timelock |
| 2 | [85] | execute runs a proposal that was canceled after queue |
| | | **Below Confidence Threshold** |
| 3 | [70] | propose checks current votes, so borrowed votes pass the threshold |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The proposer can cancel a passed proposal at any time** — `GovernorWithSnapshot.cancel` — Code smells: cancel has no state check other than executed — The proposer cancels a proposal that voters passed. The intended cancel rules are unverified.
- **The snapshot is the proposal block and there is no voting delay** — `GovernorWithSnapshot.castVote` — Code smells: snapshotBlock = block.number; getPastVotes of the current block reverts in OpenZeppelin Votes; tokens bought in the proposal block count — Votes cast in the proposal block revert, and a holder who buys in that block votes with the new tokens. The token implementation is out of scope.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
