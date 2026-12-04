# scv-scan report: 2024-01-renft

Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328, run solo per its SKILL.md (Phase 1 cheatsheet, Phase 2 grep + semantic sweep, Phase 3 reference-file validation, Phase 4 report). Scope: the 12 files in `scope.txt` under `smart-contracts/` (all `pragma ^0.8.20`). Pass A grep hits: `passA_grep.txt` (116 lines). Paths below are relative to `smart-contracts/`.

### Unsecure Signatures (EIP-712): OrderMetadata hash omits orderType and emittedExtraData

**File:** `src/packages/Signer.sol` L218-L240 (used by `src/policies/Create.sol` L548-L560 and L740-L748)
**Severity:** High

**Description:** The `OrderMetadata` type string declares `uint8 orderType,uint256 rentDuration,Hook[] hooks,bytes emittedExtraData`, but `_deriveOrderMetadataHash` encodes only `rentDuration` and the hooks hash. The lender-signed Seaport `zoneHash` and the protocol signer's `RentPayload` signature therefore do not bind the order type or the emitted extra data. A fulfiller can submit a metadata struct with a different `orderType` (e.g. turn a lender's order into a PAYEE order, which `_rentFromZone` does not record in storage, or switch between BASE/PAY when the item layout allows), so the rental is created under terms the lender never signed; for an unrecorded order the lender's assets are not protected by the guard or reclaimable via `stopRent`.

**Code:**
```solidity
return keccak256(abi.encode(
    _ORDER_METADATA_TYPEHASH,
    metadata.rentDuration,
    keccak256(abi.encodePacked(hookHashes))
));
```

**Recommendation:** Hash every field of the type string: `orderType`, `rentDuration`, hooks hash and `keccak256(emittedExtraData)`.

### Unsecure Signatures (EIP-712): rental-order hash omits rentalWallet

**File:** `src/packages/Signer.sol` L162-L196; `src/policies/Stop.sol` L265-L306
**Severity:** Medium

**Description:** `RentalOrder` declares `address rentalWallet`, but `_deriveRentalOrderHash` does not encode it. `stopRent` trusts the caller-supplied `order.rentalWallet` for `execTransactionFromModule`, the rental IDs passed to `removeRentals`, and hooks, while the only integrity check is that hash. The stored order hash does not tie the order to the safe that holds the assets, so a stopper can name a different rental safe that holds the same token IDs/amounts, reclaiming from and unblocking the wrong safe.

**Recommendation:** Include `order.rentalWallet` in the encoded hash.

### Inadherence to Standards (EIP-712): non-standard type hashes

**File:** `src/packages/Signer.sol` L339-L405
**Severity:** Medium

**Description:** `rentalOrderTypeHash` is `keccak256(abi.encode(rentalOrderTypeString, hookTypeString, itemTypeString))`. `abi.encode` of `bytes` adds offsets and lengths, so this is not the EIP-712 `encodeType` hash. `rentPayloadTypeHash` omits the referenced `Hook` type and does not order the referenced types alphabetically. Wallets and off-chain signers that follow EIP-712 produce digests the contract will not accept (signatures fail to verify, so orders cannot be created).

**Recommendation:** Build each type hash as `keccak256(abi.encodePacked(primaryType, referencedTypesSortedAlphabetically...))`.

### DoS with (Unexpected) Revert: lender or payment recipient can block stopRent

**File:** `src/packages/Reclaimer.sol` L32-L52, L89-L99; `src/modules/PaymentEscrow.sol` L100-L120, L215-L223
**Severity:** Medium

**Description:** `stopRent` returns rented assets with `safeTransferFrom` to `rentalOrder.lender`, which calls `onERC721Received`/`onERC1155Received` on a contract lender, and then pays every ERC20 item via `_safeTransfer`, which reverts on failure. A lender contract that reverts in the callback, or a lender/renter blocklisted by the payment token (USDC/USDT), makes every `stopRent`/`stopRentBatch` that includes the order revert. In a PAY order the lender can stop the renter's payout this way, and in a batch one bad order blocks all others.

**Recommendation:** Use pull payments for ERC20 settlement, and skip or escrow assets whose transfer fails instead of reverting the whole stop.

### DoS with (Unexpected) Revert: disabling a hook after rental start locks the rental

**File:** `src/policies/Stop.sol` L194-L203; `src/policies/Guard.sol` L355-L377
**Severity:** Medium

**Description:** `_removeHooks` reverts with `Shared_DisabledHook` if `STORE.hookOnStop(target)` is false at stop time. If the guard admin changes a hook's status bitmap (or the hook's `onStop` reverts) after rentals using it have started, those rentals can never be stopped and the lender's assets remain in the renter's safe.

**Recommendation:** Skip hooks that are no longer enabled for stop instead of reverting, or record hook status at rental start.

### Transaction-Ordering Dependence: rental safe deployment can be front-run

**File:** `src/policies/Factory.sol` L138-L193
**Severity:** Medium

**Description:** `deployRentalSafe` uses a predictable salt nonce `keccak256(abi.encode(STORE.totalSafes() + 1, block.chainid))` and a publicly visible initializer. An attacker who sees the transaction can call `safeProxyFactory.createProxyWithNonce` directly with the same singleton, initializer and nonce, deploying the proxy first; the victim's `createProxyWithNonce` then reverts on the CREATE2 collision. The attacker's safe is not registered in `STORE`, so `totalSafes` does not advance and the grief can be repeated for every user.

**Recommendation:** Include `msg.sender` (or a user nonce) in the salt, or catch the collision and register the existing proxy.

### Inadherence to Standards: fee-on-transfer / rebasing payment tokens desync escrow accounting

**File:** `src/policies/Create.sol` L563-L568; `src/modules/PaymentEscrow.sol` L248-L250, L377-L392
**Severity:** Low

**Description:** `increaseDeposit` records the nominal Seaport item amount, not the amount actually received. With fee-on-transfer tokens the escrow's synced balance exceeds its holdings, so later settlements pay out of other rentals' deposits or revert. `skim` reverts with underflow when the true balance is below the synced balance (negative rebase).

**Recommendation:** Whitelist supported payment tokens or measure balance deltas.

### Reentrancy: external callbacks before rental removal in stopRent

**File:** `src/policies/Stop.sol` L265-L306
**Severity:** Low

**Description:** `stopRent` runs hooks, reclaims via `safeTransferFrom` (lender callback) and settles ERC20 payments before `STORE.removeRentals` deletes the order and decrements `rentedAssets`. During the callback the order is still recorded as active and the guard still treats the assets as rented. There is no `nonReentrant`. No direct fund-theft path was confirmed, because a reentrant stop of the same order fails when the hash is removed twice.

**Recommendation:** Remove the rental from storage before the external interactions (checks-effects-interactions), or add a reentrancy guard.

### Guard blocks non-rented ERC1155 balance of a rented ID

**File:** `src/policies/Guard.sol` L246-L253; `src/modules/Storage.sol` L118-L128
**Severity:** Low

**Description:** For `safeTransferFrom` on ERC1155 the guard reverts whenever any amount of that ID is rented (`rentedAssets != 0`), ignoring the transferred amount. A renter who owns extra units of the same ID cannot move their own tokens until all rentals of that ID end.

**Recommendation:** Compare the transferred amount with the safe's balance minus the rented amount.

## Discarded candidates
- `Reclaimer.reclaimRentalOrder` callable by anyone: requires delegatecall context equal to `rentalWallet`; delegatecalls from safes are restricted by the guard's whitelist (documented false positive).
- `Factory.initializeRentalSafe` unprotected: only effective via delegatecall from the safe, which is guard-restricted.
- `Create2Deployer.deploy` front-running: salt bound to `msg.sender`.
- Signature replay: domain separator includes `chainid` and `address(this)`; payload has `expiration` and `intendedFulfiller`; OpenZeppelin ECDSA handles malleability and the zero address.
- `_calculatePaymentProRata` precision: multiplies before dividing, with explicit rounding.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 5     |
| Low      | 3     |
| Info     | 0     |
