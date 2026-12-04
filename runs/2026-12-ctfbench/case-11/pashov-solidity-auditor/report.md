# 🔐 Security Review — case-11 (MerkleAirdrop, single claim)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. Owner can replace the merkle root and reassign the airdrop**

`MerkleAirdrop.setMerkleRoot` · Confidence: 75

**Description**
setMerkleRoot lets the owner write any root at any time, so the owner commits a new tree that pays the token balance to an address the owner controls.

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

The gate clears under the **retroactive sweep** amplifier: the owner rewrites claim entitlements that users already relied on, which redirects tokens held by the contract.

---

### Analysis

- **Math / boundary:** the leaf is `keccak256(abi.encodePacked(uint256 nonce, address receiver, uint256 amount))`. All fields are fixed width, so `encodePacked` is unambiguous and no leaf-collision path exists.
- **Invariant:** `paid[leaf]` is set before `safeTransfer`, so a leaf pays once and a reentrant or repeated claim is blocked.
- **Periphery:** `token.safeTransfer` uses SafeERC20, so a non-standard return does not corrupt accounting.
- **Access:** `claim` is permissionless but pays the committed `receiver`, so a third-party caller cannot redirect the payout. The only privileged risk is the mutable root, reported above.

---

## Leads

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
