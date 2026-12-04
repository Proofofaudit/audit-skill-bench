# 🔐 contract-auditor — 2024-01-renft (smart-contracts)

`src/modules/PaymentEscrow.sol` · `src/modules/Storage.sol` · `src/packages/Accumulator.sol` · `src/packages/Reclaimer.sol` · `src/packages/Signer.sol` · `src/policies/Admin.sol` · `src/policies/Create.sol` · `src/policies/Factory.sol` · `src/policies/Guard.sol` · `src/policies/Stop.sol` · `src/Create2Deployer.sol` · `src/Kernel.sol` · DEEP · 2026-12-04

| # | Severity | Title |
|---|----------|-------|
| 1 | Critical | Guard Allows setFallbackHandler, Letting Renter Steal Rented NFTs |
| 2 | High     | disableModule Check Reads prevModule, Letting Renter Remove Stop Policy |
| 3 | Medium   | EIP-712 Hashes Omit Typed Fields And Use Malformed Typehashes |
| 4 | Medium   | Push-Based Settlement Lets One Reverting Transfer Block stopRent |
| 5 | Low      | Identical Order Hashes From Partial Fills Share One Storage Flag |
| 6 | Low      | Predictable Safe Salt Lets Anyone Front-Run deployRentalSafe |
| 7 | Design   | Active onTransaction Hook Skips All Guard Selector Checks |

### Coverage

| Contract | Functions Analyzed | Analysis |
|----------|-------------------|----------|
| Create.sol | 2 / 2 | DFS by Agent 1 (creation, hashing) |
| Stop.sol | 4 / 4 | DFS by Agent 2 (stop, settlement) |
| PaymentEscrow.sol | 8 / 8 | DFS by Agent 2; boundary-check by Agent 1 (increaseDeposit) |
| Storage.sol | 11 / 11 | DFS by Agent 2; boundary-check by Agents 1 and 3 |
| Guard.sol | 5 / 5 | DFS by Agent 3 (guard) |
| Factory.sol | 3 / 3 | DFS by Agent 3 |
| Admin.sol | 9 / 9 | DFS by Agent 3 |
| Kernel.sol | 3 / 3 | DFS by Agent 3 |
| Create2Deployer.sol | 1 / 1 | DFS by Agent 3 |
| Signer / Reclaimer / Accumulator | all functions | DFS by Agents 1 and 2 |

---

## [Critical] 1. Guard Allows setFallbackHandler, Letting Renter Steal Rented NFTs

> `Safe.execTransaction(to = safe, data = setFallbackHandler(nftContract))`
>   → `Guard.checkTransaction()` → `_checkTransaction()` → **allowed**
>     → `safe.transferFrom(safe, attacker, tokenId)` → `FallbackManager.fallback()` → `nft.transferFrom()` → **rented NFT stolen**

`Guard._checkTransaction` · guard: **Guard selector filter (incomplete)**

**Precondition** — renter (Safe owner) with an active rental in their reNFT Safe.

**Impact** — every rented ERC721/ERC1155 in the Safe can be moved out by the renter; the lender loses the NFT permanently.

**Description** — `_checkTransaction` (L195-293) blocks only listed selectors, so `setFallbackHandler` (0xf08a0323) passes; Safe 1.4.1's `FallbackManager` forwards unknown calls with a plain `call` from the Safe (FallbackManager L74), so with the handler set to the NFT contract, `safe.transferFrom(...)` becomes a token transfer authorized by the Safe and never seen by the Guard.

**Assumptions** — Safe 1.4.1 as vendored in lib/safe-contracts; a fork test that sets the handler and calls `transferFrom` on the Safe would confirm.

```diff
             if (selector == gnosis_safe_set_guard_selector) {
                 revert Errors.GuardPolicy_UnauthorizedSelector(gnosis_safe_set_guard_selector);
             }
+            if (selector == gnosis_safe_set_fallback_handler_selector) { // 0xf08a0323
+                revert Errors.GuardPolicy_UnauthorizedSelector(gnosis_safe_set_fallback_handler_selector);
+            }
```

---

## [High] 2. disableModule Check Reads prevModule, Letting Renter Remove Stop Policy

> `Safe.execTransaction(enableModule(W))`
>   → `Safe.execTransaction(disableModule(prevModule = W, module = Stop))`
>     → `Guard._checkTransaction()` checks `whitelistedExtensions(W)` → **Stop module removed; rental can never be stopped**

`Guard._checkTransaction` · guard: **_revertNonWhitelistedExtension (wrong argument)**

**Precondition** — renter with an active rental; at least one whitelisted extension W exists.

**Impact** — Stop can no longer call `execTransactionFromModule` on the Safe, so `stopRent` reverts forever; the lender never recovers the NFT, the renter keeps using it, and escrowed payments stay locked.

**Description** — `gnosis_safe_disable_module_offset = 0x24` (RentalConstants L62) loads arg0 `prevModule`, while `disableModule(address prevModule, address module)` takes the module to remove as arg1 (offset 0x44); the renter makes the predecessor whitelisted by enabling W first, because Safe inserts new modules at the head of the list.

**Assumptions** — assumes the admin whitelists at least one extension (the feature exists for that purpose); a test that enables W and then disables Stop would confirm.

```diff
-uint256 constant gnosis_safe_disable_module_offset = 0x24;
+uint256 constant gnosis_safe_disable_module_offset = 0x44;
```

---

## [Medium] 3. EIP-712 Hashes Omit Typed Fields And Use Malformed Typehashes

> `Create.validateOrder()` → `_deriveRentPayloadHash()` → `_deriveOrderMetadataHash()`
> `Stop.stopRent(order)` → `_deriveRentalOrderHash()` → **hashes do not bind all declared fields**

`Signer._deriveRentalOrderHash` · guard: **none**

**Precondition** — none for the encoding error; exploiting the unbound fields needs an order whose other constraints still pass.

**Impact** — signatures from standard EIP-712 tooling for the declared types never verify; the CREATE_SIGNER signature and the lender's zoneHash do not commit to `orderType` or `emittedExtraData`; and the stored rental id does not commit to `rentalWallet`, so `stopRent` accepts an order with a substituted `rentalWallet` and reclaims items from another Safe holding the same ERC1155 id and amount, corrupting that rental.

**Description** — `_deriveRentalOrderHash` (L181-194) skips `order.rentalWallet` although the type string (L363) lists it, `_deriveOrderMetadataHash` (L231-238) hashes only `rentDuration` and hooks although its type string (L385) lists `orderType` and `emittedExtraData`, the RentalOrder typehash (L373-375) uses `abi.encode` of strings, and the RentPayload typehash (L394-400) omits the referenced `Hook` type and does not sort referenced types.

**Assumptions** — the wallet-substitution impact needs two Safes renting the same ERC1155 id and a stoppable order (expired BASE order or lender-stopped PAY order); not tested.

```diff
                     order.lender,
                     order.renter,
+                    order.rentalWallet,
                     order.startTimestamp,
```

---

## [Medium] 4. Push-Based Settlement Lets One Reverting Transfer Block stopRent

> `Stop.stopRent(order)` → `ESCRW.settlePayment()` → `_settlePaymentProRata()` → `_safeTransfer(token, renter, renterAmount)` → **revert; NFT never reclaimed**

`PaymentEscrow._settlePayment` · guard: **none**

**Precondition** — PAY order whose renter is blacklisted by the payment token (e.g. USDC), or a token that reverts on zero-value transfers when `renterAmount` or `lenderAmount` is 0.

**Impact** — reclaim and settlement are one transaction, so the lender cannot recover the NFT and escrowed funds stay locked while the revert condition holds.

**Description** — `_settlePaymentProRata` (L175-178) and `_settlePaymentInFull` (L201) push tokens to both parties, `_safeTransfer` reverts on failure (L115-117), and `Stop.stopRent` (L293-302) runs reclaim and settlement atomically.

**Assumptions** — assumes blacklistable or zero-transfer-reverting tokens can be used as payment; no token allow-list was found in scope.

```diff
-        _safeTransfer(token, renter, renterAmount);
+        if (renterAmount != 0 && !_trySafeTransfer(token, renter, renterAmount)) {
+            claimable[token][renter] += renterAmount; // pull fallback
+        }
```

---

## [Low] 5. Identical Order Hashes From Partial Fills Share One Storage Flag

> `Create._rentFromZone()` ×2 (same Seaport order hash, block, wallet) → `STORE.addRentals(sameHash)` → first `stopRent` deletes the flag → **second rental unstoppable**

`Storage.addRentals` · guard: **none**

**Precondition** — a partially fillable ERC1155 Seaport order filled twice in one block into the same Safe with identical parameters.

**Impact** — `rentedAssets` counts both fills but only one stop succeeds; the second batch of tokens stays locked in the renter's Safe.

**Description** — `addRentals` (L194) sets `orders[orderHash] = true` without checking that it was unset, while `removeRentals` (L221-226) deletes it on first use.

---

## [Low] 6. Predictable Safe Salt Lets Anyone Front-Run deployRentalSafe

> `SafeProxyFactory.createProxyWithNonce(singleton, victimInitializer, keccak(totalSafes+1, chainid))` → victim `Factory.deployRentalSafe()` → **create2 collision revert**

`Factory.deployRentalSafe` · guard: **none**

**Precondition** — attacker watches the mempool.

**Impact** — the victim's deployment reverts, and the Safe the attacker creates is not registered in `STORE.deployedSafes`; the griefing is repeatable.

**Description** — the salt nonce (L184) depends only on `totalSafes + 1` and the chain id, and the initializer is public calldata, so the same proxy address can be created first directly through the factory.

---

## [Design Advisory] 7. Active onTransaction Hook Skips All Guard Selector Checks

> `Guard.checkTransaction()` → `hook != 0 && isActive` → `_forwardToHook()` → **_checkTransaction not executed**

`Guard.checkTransaction` · guard: **hook**

**Precondition** — GUARD_ADMIN has set an active hook for a target contract.

**Impact** — for that target, rental protection (transfer and approve checks) depends entirely on the hook's code.

**Description** — L338-344 run either the hook or `_checkTransaction`, never both.

**Design Intent** — inline comments at L337-342: forward to the hook when one is active, "Otherwise, check the transaction".

---
