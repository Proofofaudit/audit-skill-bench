# 🔐 Security Review — autonomous-audit-case-006

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/MetaTransferGateway.sol` · `./src/TokenRegistry.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[95] **1. executeTokenTransfer signatures have no nonce and do not name the token**

`MetaTransferGateway.executeTokenTransfer` · Confidence: 95

**Description**
Any caller replays one signature many times and with any allowed token, because the struct hash has no nonce and no token field.

**Fix**

```diff
-    bytes32 private constant TRANSFER_TYPEHASH = keccak256(
-        "Transfer(address from,address to,uint256 amount,uint256 deadline)"
-    );
+    bytes32 private constant TRANSFER_TYPEHASH = keccak256(
+        "Transfer(address token,address from,address to,uint256 amount,uint256 nonce,uint256 deadline)"
+    );
-        bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, deadline));
+        bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, tokenAddr, from, to, amount, nonces[from]++, deadline));
```

---

[95] **2. executeTransfer accepts the same signature again and again**

`MetaTransferGateway.executeTransfer` · Confidence: 95

**Description**
Any caller replays a used signature, because the digest holds no nonce, chain id or contract address, so the caller moves all approved tokens of the signer to to.

**Fix**

```diff
-        bytes32 digest = keccak256(abi.encodePacked(from, to, amount, deadline));
-        address signer = digest.toEthSignedMessageHash().recover(signature);
+        bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, nonces[from]++, deadline));
+        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
+        address signer = digest.recover(signature);
```

---

[60] **3. The gateway ignores the transferFrom result**

`MetaTransferGateway.executeTransfer` · Confidence: 60

**Description**
With a token that returns false, the gateway emits a transfer event for a transfer that did not happen.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [95] | executeTokenTransfer signatures have no nonce and do not name the token |
| 2 | [95] | executeTransfer accepts the same signature again and again |
| | | **Below Confidence Threshold** |
| 3 | [60] | The gateway ignores the transferFrom result |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The relayer fee is not part of the signed message** — `MetaTransferGateway.setRelayerFee` — Code smells: relayerFee has no upper bound and is read at execution time, not signed — The admin raises relayerFee before a pending transfer runs, so the recipient gets less than the signer expected. It needs an admin action.
- **dailyTransferLimit is stored but never enforced** — `TokenRegistry.setDailyLimit` — Code smells: MetaTransferGateway reads only isAllowed; re-registration after deregisterToken pushes a duplicate into _tokenList — Transfers of an allowed token have no daily limit, and getAllowedTokens lists a re-registered token twice. The intended use of the limit is unverified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
