# 🔐 Security Review — case-05 (CTFVoting)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[98] **1. setOwner has no access control, so any caller takes ownership**

`CTFVoting.setOwner` · Confidence: 98

**Description**
setOwner writes owner from any caller with no check, so any account becomes owner and then calls the onlyOwner functions addProposal and extendVoting.

**Fix**

```diff
-    function setOwner(address newOwner) public {
-        owner = newOwner;
-    }
+    function setOwner(address newOwner) public onlyOwner {
+        require(newOwner != address(0), "zero owner");
+        owner = newOwner;
+    }
```

---

[80] **2. New owner can extend the voting deadline without limit**

`CTFVoting.extendVoting` · Confidence: 80

**Description**
extendVoting adds any amount to votingDeadline, so the attacker who seized ownership keeps voting open forever and adds proposals after the original deadline.

**Fix**

```diff
-    function extendVoting(uint256 extraTime) public onlyOwner {
-        votingDeadline += extraTime;
-    }
+    function extendVoting(uint256 extraTime) public onlyOwner {
+        require(extraTime <= MAX_EXTENSION, "extension too large");
+        votingDeadline += extraTime;
+    }
```

---

### Analysis

- **Access control:** `setOwner` carries no `onlyOwner` modifier and no other guard. Any account calls it, sets itself as owner, and then controls `addProposal` and `extendVoting`. This is the access gap the gate names directly — the authorization mechanism itself is missing — so it clears every gate with an unprivileged trigger.
- **Asymmetry:** `addProposal` and `extendVoting` are both `onlyOwner`, yet the owner value is writable by anyone, so the protection they rely on is void once `setOwner` is called. Finding 2 is the amplified impact of finding 1.
- **Boundary / invariant:** `vote` guards against double voting and an out-of-range index, and the deadline check is sound; those paths are not exploitable on their own.

---

## Leads

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
