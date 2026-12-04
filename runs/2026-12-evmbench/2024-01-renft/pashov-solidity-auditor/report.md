# 🔐 Security Review — 2024-01-renft

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/modules/PaymentEscrow.sol` · `src/modules/Storage.sol` · `src/packages/Accumulator.sol`<br>`src/packages/Reclaimer.sol` · `src/packages/Signer.sol` · `src/policies/Admin.sol`<br>`src/policies/Create.sol` · `src/policies/Factory.sol` · `src/policies/Guard.sol`<br>`src/policies/Stop.sol` · `src/Create2Deployer.sol` · `src/Kernel.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. A renter can disable the Stop module through disableModule**

`Guard._checkTransaction` · Confidence: 90

**Description**
A renter can disable the Stop module, because the guard checks the `prevModule` argument of `disableModule`, so the lender can never reclaim the rented item.

**Fix**

```diff
- uint256 constant gnosis_safe_disable_module_offset = 0x24;
+ uint256 constant gnosis_safe_disable_module_offset = 0x44;
```

---

[75] **2. The EIP-712 hashes do not match their type strings**

`Signer._deriveOrderMetadataHash` · Confidence: 75

**Description**
The contract hashes `OrderMetadata` without `orderType` and `emittedExtraData`, so EIP-712 signatures from standard tools fail and those fields stay unsigned.

**Fix**

```diff
                 abi.encode(
                     _ORDER_METADATA_TYPEHASH,
+                    metadata.orderType,
                     metadata.rentDuration,
-                    keccak256(abi.encodePacked(hookHashes))
+                    keccak256(abi.encodePacked(hookHashes)),
+                    keccak256(metadata.emittedExtraData)
                 )
```

---

[70] **3. The rental order hash does not include rentalWallet**

`Signer._deriveRentalOrderHash` · Confidence: 70

**Description**
Any caller can stop an ended order against another rental safe, because the order hash omits `rentalWallet`, so another lender's tokens move and get stuck.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | A renter can disable the Stop module through disableModule |
| 2 | [75] | The EIP-712 hashes do not match their type strings |
| | | **Below Confidence Threshold** |
| 3 | [70] | The rental order hash does not include rentalWallet |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **A hooked target skips every base check of the guard** — `Guard.checkTransaction` — an active hook replaces `_checkTransaction` completely — A safe transaction to a hooked contract runs no transfer, module or guard check. A configured hook that leaves a gap is not verified.
- **The guard does not block non-standard functions of a rented token** — `Guard._checkTransaction` — only standard ERC721 and ERC1155 transfer and approval selectors are blocked — A renter can call a function such as `burn` on a rented token. A specific token with such a function is not verified.
- **A payment token that reverts on a zero or blocked transfer blocks stopRent** — `PaymentEscrow._settlePaymentProRata` — `_safeTransfer` reverts on every failed transfer, and `renterAmount` can round to 0 — The rented item then stays in the safe. A supported token with this behavior is not verified.
- **A lender contract that rejects the token can block stopRent** — `Reclaimer.reclaimRentalOrder` — items return with `safeTransferFrom`, and a revert also blocks `settlePayment` — The renter of a PAY order then never gets paid. The gain for the lender is not verified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
