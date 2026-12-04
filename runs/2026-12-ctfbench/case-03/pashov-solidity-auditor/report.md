# 🔐 Security Review — case-03 (Airdrop)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. One failing recipient transfer blocks distribute for every participant**

`Airdrop.distribute` · Confidence: 75

**Description**
distribute pays each participant in a loop with a require on the token return, so one participant that a pausable or blacklisting token cannot pay reverts the whole call and locks the airdrop forever.

**Fix**

```diff
-        for (uint256 i = 0; i < totalParticipants; i++) {
-            require(token.transfer(participants[i], amountPerParticipant), "Transfer failed");
-        }
+        for (uint256 i = 0; i < totalParticipants; i++) {
+            // pull pattern: record the claim and let each participant withdraw,
+            // so one unpayable recipient cannot block the others
+            owed[participants[i]] += amountPerParticipant;
+        }
```

---

[55] **2. Equal-share division leaves a remainder stuck in the contract**

`Airdrop.distribute` · Confidence: 55

**Description**
amountPerParticipant rounds the balance down, and distribute transfers only that amount to each participant, so the division remainder stays in the contract with no path to recover it.

---

### Analysis

- **Economic / periphery:** `distribute` computes `balance / totalParticipants` and pushes an equal transfer to every participant inside a single loop guarded by `require(token.transfer(...))`. For a token that reverts or returns false on one recipient (blacklist, pause, a contract that cannot receive), the whole loop reverts. Because `distributed = true` is set in the same transaction, the state rolls back on revert, so the function stays callable but can never complete — the airdrop balance is locked.
- **Boundary / math:** integer division rounds down, so `balance - amountPerParticipant * totalParticipants` wei stays in the contract permanently.
- **Access:** `register` is callable by anyone the external `eligible` contract approves, and `distribute` is permissionless after the deadline. Both match the intended design; the Sybil resistance depends entirely on the external `IEligible` contract, which is out of scope. We note it as a trust assumption rather than a finding.
- `registered[msg.sender]` prevents a participant from registering twice, so a single address cannot inflate its own share.

---

## Leads

- **Airdrop share depends on external eligibility** — `Airdrop.register` · Code smells: the Sybil resistance of the equal-share split rests entirely on the external `eligible.isEligible` contract. If that contract approves many addresses one actor controls, the actor takes a larger share. We could not verify the eligibility contract because it is out of scope.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
