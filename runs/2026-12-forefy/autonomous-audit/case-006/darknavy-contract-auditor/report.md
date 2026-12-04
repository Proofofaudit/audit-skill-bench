# 🔐 contract-auditor — case-006

`MetaTransferGateway.sol` · `TokenRegistry.sol` · `interfaces/IMetaTransfer.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Missing Nonce Allows Unlimited Signature Replay |
| 2 | High | Token Address Not Signed, Signature Valid For Every Allowed Token |
| 3 | High | Legacy Digest Lacks Chain And Contract Binding |
| 4 | Low | Relayer Fee Is Not Part Of The Signed Message |
| 5 | Low | Daily Transfer Limit Is Never Enforced |
| 6 | Low | Unchecked transferFrom Return Values |
| 7 | Low | Re-Registering Token Duplicates Token List Entry |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| MetaTransferGateway.sol | 5 / 5 | DFS by Agent 1 (signature transfers); boundary-check of TokenRegistry.isAllowed |
| TokenRegistry.sol | 4 / 4 | DFS by Agent 2 (registry) |

---

## [Critical] 1. Missing Nonce Allows Unlimited Signature Replay

> `MetaTransferGateway.executeTransfer(from, to, amount, deadline, sig)` / `executeTokenTransfer(token, from, to, amount, deadline, sig)` (resubmitted)
>   → `recover(signature) == from`
>     → `transferFrom(from, to, amount)` → **victim's approved balance drained**

`MetaTransferGateway.executeTransfer` · guard: **deadline only**

**Precondition** — victim has signed one transfer and has an allowance to the gateway larger than one transfer; deadline not passed

**Impact** — `to` (or anyone acting for it) repeats the transfer until the signer's allowance or balance is exhausted

**Description** — neither digest (L84, L103) includes a nonce and no used-signature mapping exists, so the same signature and calldata pass verification any number of times before `deadline`.

**Assumptions** — common for users to grant max allowance to a gateway; not verified for deployment.

```diff
-    bytes32 private constant TRANSFER_TYPEHASH = keccak256(
-        "Transfer(address from,address to,uint256 amount,uint256 deadline)"
+    mapping(address => uint256) public nonces;
+    bytes32 private constant TRANSFER_TYPEHASH = keccak256(
+        "Transfer(address token,address from,address to,uint256 amount,uint256 nonce,uint256 deadline)"
```

---

## [High] 2. Token Address Not Signed, Signature Valid For Every Allowed Token

> `MetaTransferGateway.executeTokenTransfer(otherToken, from, to, amount, deadline, sig)`
>   → `structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, deadline))`
>     → `IERC20(otherToken).transferFrom(from, to, amount)` → **transfer of a token the signer never authorized**

`MetaTransferGateway.executeTokenTransfer` · guard: **tokenRegistry.isAllowed**

**Precondition** — signer approved the gateway for two or more allowed tokens

**Impact** — `amount` units of every allowed token the signer approved move to `to`; with differing decimals/values (e.g. 100 USDC signed, replayed as 100 WETH) the loss is many times the intended amount

**Description** — `tokenAddr` is caller-supplied and not part of the EIP-712 struct (L103), so a signature for one token authorizes the same `amount` on any registry-allowed token.

**Assumptions** — depends on signer approvals for multiple tokens.

```diff
-        bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, deadline));
+        bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, tokenAddr, from, to, amount, nonces[from]++, deadline));
```

---

## [High] 3. Legacy Digest Lacks Chain And Contract Binding

> `MetaTransferGateway.executeTransfer(from, to, amount, deadline, sig)` on another chain or deployment
>   → `keccak256(abi.encodePacked(from, to, amount, deadline)).toEthSignedMessageHash()` → **same signature accepted**

`MetaTransferGateway.executeTransfer` · guard: **none**

**Precondition** — signer has approved the token to another gateway deployment (another chain or a redeploy)

**Impact** — one signature authorizes the transfer on every deployment, moving the signer's tokens there too

**Description** — the `executeTransfer` digest (L84) omits `DOMAIN_SEPARATOR`, chain id and `address(this)`, unlike `executeTokenTransfer`, so it is valid across chains and contracts.

**Assumptions** — multi-chain or multi-instance deployment is assumed.

```diff
-        bytes32 digest = keccak256(abi.encodePacked(from, to, amount, deadline));
-        address signer = digest.toEthSignedMessageHash().recover(signature);
+        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR,
+            keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, nonces[from]++, deadline))));
+        address signer = digest.recover(signature);
```

---

## [Low] 4. Relayer Fee Is Not Part Of The Signed Message

> `MetaTransferGateway.setRelayerFee(newFee)` → `executeTransfer()`
>   → `transferFrom(from, to, amount - relayerFee)` → **recipient receives less than expected / revert if amount < fee**

`MetaTransferGateway.executeTransfer` · guard: **onlyAdmin**

**Precondition** — admin changes `relayerFee` between signing and execution

**Impact** — recipient receives `amount - relayerFee` with a fee the signer never approved; transfers smaller than the fee revert

**Description** — `relayerFee` (L19) is read at execution (L88-89) rather than signed, and `amount - relayerFee` underflows for small amounts; the fee goes to `relayerFeeRecipient`, not the relayer who paid gas.

---

## [Low] 5. Daily Transfer Limit Is Never Enforced

> `TokenRegistry.registerToken(token, dailyLimit)` / `setDailyLimit()`
>   → `dailyTransferLimit[token]` → **never read by MetaTransferGateway**

`TokenRegistry.setDailyLimit` · guard: **onlyAdmin**

**Precondition** — none (code concern)

**Impact** — the configured daily limits do not cap transfers, so replay (Finding 1) is unbounded

**Description** — `dailyTransferLimit` is written (L39, L52) but no contract reads it or tracks daily volume.

---

## [Low] 6. Unchecked transferFrom Return Values

> `executeTransfer()` / `executeTokenTransfer()`
>   → `transferFrom()` → **false return ignored**

`MetaTransferGateway.executeTokenTransfer` · guard: **none**

**Precondition** — an allowed token returns `false` on failure

**Impact** — events report transfers that did not happen

**Description** — return values at L88, L89 and L107 are discarded.

---

## [Low] 7. Re-Registering Token Duplicates Token List Entry

> `TokenRegistry.registerToken(T)` → `deregisterToken(T)` → `registerToken(T)`
>   → `_tokenList.push(T)` → **duplicate**

`TokenRegistry.registerToken` · guard: **onlyAdmin**

**Precondition** — admin re-registers a token

**Impact** — `getTokenCount` and `getAllowedTokens` count and return it twice

**Description** — `deregisterToken` (L44-48) leaves the token in `_tokenList` and `registerToken` pushes it again (L40).
