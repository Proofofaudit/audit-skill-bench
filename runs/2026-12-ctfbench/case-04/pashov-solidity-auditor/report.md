# 🔐 Security Review — case-04 (MerkleAirdrop, partial payouts)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. Owner can replace the merkle root and redirect unclaimed tokens**

`MerkleAirdrop.setMerkleRoot` · Confidence: 75

**Description**
setMerkleRoot lets the owner write any root at any time, so the owner commits a new tree that assigns the remaining token balance to an address the owner controls and claims it.

**Fix**

```diff
-    function setMerkleRoot(bytes32 _merkleRoot) external onlyOwner {
-        merkleRoot = _merkleRoot;
-    }
+    // set the root once, or gate changes behind a timelock, so the owner
+    // cannot rewrite entitlements after users rely on the published tree
+    function setMerkleRoot(bytes32 _merkleRoot) external onlyOwner {
+        require(merkleRoot == bytes32(0), "root already set");
+        merkleRoot = _merkleRoot;
+    }
```

The gate in `judging.md` normally rejects an owner-only action, but it clears here under the **retroactive sweep** amplifier: the owner rewrites entitlements that users already relied on, and the write changes the destination of tokens already held by the contract.

---

### Analysis

- **Math / boundary:** the leaf is `keccak256(abi.encodePacked(uint96 nonce, address receiver, uint256 amount))`. All three fields are fixed width (12 + 20 + 32 bytes), so `encodePacked` is unambiguous and no second field can shift into another — no leaf-collision path.
- **Invariant:** `payouts[leaf] + payout <= amount` with `payouts[leaf] += payout` caps the cumulative claim for a leaf at the committed `amount`. Partial claims across several calls are intended and stay bounded.
- **Periphery:** `token.safeTransfer` uses SafeERC20, so a non-standard return value does not break accounting.
- **Access:** `claim` is permissionless but pays the committed `receiver`, so a third party calling on the receiver's behalf only helps the receiver.

The remaining risk is the mutable root, reported above.

---

## Leads

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
