# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Renter can steal rented NFTs by setting the Safe fallback handler to the token contract](#h-01) |
| H-02 | [[H-02] - Guard validates prevModule instead of module in disableModule, letting the renter remove the Stop policy](#h-02) |
| M-01 | [[M-01] - Rental order hash omits rentalWallet, so stopRent does not bind the order to its Safe](#m-01) |
| M-02 | [[M-02] - Order metadata hash omits orderType and emittedExtraData](#m-02) |
| L-01 | [[L-01] - EIP-712 type strings for RentalOrder and RentPayload are built incorrectly](#l-01) |
| L-02 | [[L-02] - Disabling a hook's onStop bit after a rental starts permanently blocks stopRent](#l-02) |

The report contains 6 issues, with severity distribution 2 high, 2 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `solo-2024-01-renft`
- Repository: unavailable (local copy of case src)
- Commit: unavailable (case src is not a git checkout)
- Elapsed time: about 5m wall clock for this case (06:30 to 06:35 UTC)
- Models used: Kiro Auto (workflow default; exact backing model not visible)
- Tokens used: unavailable
- Estimated spend: unavailable
- Audit profile: `default` topology, reduced and emulated (see "Run fidelity")

## Run fidelity

The Ultrafuzz orchestrator could not run here. It needs an agent CLI (Codex `gpt-5.5` by default, or Claude Code, Kimi, OpenCode or Pi) with credentials, and none of these exist in this sandbox. It also needs `pnpm install` and `references sync` from the network. The Kiro Auto agent instead followed the Ultrafuzz prompt sequence by hand: setup, threat model, threat and class goal hunters plus the roaming goal, Foundry PoCs, dedupe, triage (done as one reviewer, not a 4-pass quorum), the Impact x Likelihood matrix, and this report shape. JSON schema validation, the OWASP SCS reference database, property lenses and stateful-invariant campaigns were not run.

Generated tests: `smart-contracts/test/ultrafuzz/UltrafuzzPoC.t.sol`, 4 PoCs, all pass under `forge test`. A copy sits next to this report.

## [H-01] - Renter can steal rented NFTs by setting the Safe fallback handler to the token contract

A renter can move a rented ERC721 out of their rental Safe without the guard seeing it. `Guard._checkTransaction` (src/policies/Guard.sol:195-300) does not block `setFallbackHandler`. Once the renter sets the fallback handler to the token contract, the Safe forwards any unknown call to the token with `msg.sender == safe`.

### Severity

- **Impact**: High: the renter takes the lender's NFT for good.
- **Likelihood**: High: any renter can do it with two transactions.
- **Source nodes**: `dynamic:threat:guard:selector-bypass`, `goal-roaming`

### Proof of Concept

1. Bob rents Alice's ERC721 #0 into his rental Safe.
2. Bob runs the Safe transaction `setFallbackHandler(erc721)`, which the guard allows.
3. Bob calls `transferFrom(safe, bob, 0)` on the Safe address. The NFT is now in Bob's EOA (`test_renterStealsNFTViaFallbackHandler`).

### Remediation

Block `setFallbackHandler` in `_checkTransaction`, or allow it only for whitelisted handlers.

## [H-02] - Guard validates prevModule instead of module in disableModule, letting the renter remove the Stop policy

A renter can disable the Stop module, after which rentals can never be stopped. `gnosis_safe_disable_module_offset = 0x24` reads the first argument of `disableModule(prevModule, module)`, so the whitelist check runs on `prevModule` (src/policies/Guard.sol:255-264).

### Severity

- **Impact**: High: the lender's assets stay in the renter's Safe permanently.
- **Likelihood**: Medium: at least one extension must be whitelisted by the admin.
- **Source nodes**: `dynamic:threat:guard:module-management`

### Proof of Concept

1. The admin whitelists an extension. Bob rents Alice's NFT.
2. Bob enables the extension, which makes the module list SENTINEL → extension → Stop.
3. Bob calls `disableModule(extension, stop)`. The check passes on `extension` and Stop is removed.
4. After expiry, Alice's `stopRent` reverts and the NFT stays in Bob's Safe (`test_renterDisablesStopModule`).

### Remediation

Set `gnosis_safe_disable_module_offset` to `0x44` so the check reads the `module` argument.

## [M-01] - Rental order hash omits rentalWallet, so stopRent does not bind the order to its Safe

A stopper can pass any rental Safe in `order.rentalWallet` and the stored hash still matches. `_deriveRentalOrderHash` (src/packages/Signer.sol:162-195) never encodes `rentalWallet` although the typehash declares it. `stopRent` uses `order.rentalWallet` both to reclaim items and to decrement `rentedAssets`.

### Severity

- **Impact**: High: with ERC1155 rentals of the same id in two Safes, the items come out of the wrong Safe.
- **Likelihood**: Low: it needs matching ERC1155 rentals across Safes. The cross-Safe path was argued from the code. Only the hash omission was reproduced (`test_rentalOrderHashIgnoresRentalWallet`).
- **Source nodes**: `dynamic:class:signature-replay`

### Remediation

Encode `order.rentalWallet` in `_deriveRentalOrderHash` in the position the typehash declares.

## [M-02] - Order metadata hash omits orderType and emittedExtraData

A fulfiller can choose `orderType` and `emittedExtraData` without breaking the lender's zone hash or the protocol signature. `_deriveOrderMetadataHash` (src/packages/Signer.sol:218-235) leaves both fields out of the encoding although the typehash declares them (`test_orderMetadataHashIgnoresOrderType`).

### Severity

- **Impact**: Medium: order terms and emitted data are not authenticated. Only `_convertToItems` shape checks limit the order type.
- **Likelihood**: Medium.
- **Source nodes**: `dynamic:class:signature-replay`

### Remediation

Encode `metadata.orderType` and `keccak256(metadata.emittedExtraData)` in `_deriveOrderMetadataHash`.

## [L-01] - EIP-712 type strings for RentalOrder and RentPayload are built incorrectly

Wallets signing through standard EIP-712 tooling produce signatures that do not match on-chain. `rentalOrderTypeHash` uses `abi.encode` of the type strings and puts the referenced types in the wrong order. `rentPayloadTypeHash` orders the referenced types incorrectly and omits `Hook` (src/packages/Signer.sol:355-405).

### Severity

- **Impact**: Low.
- **Likelihood**: High.
- **Source nodes**: `dynamic:class:signature-replay`

### Remediation

Build each typehash from `abi.encodePacked` of the primary type followed by the referenced types in alphabetical order, including `Hook`.

## [L-02] - Disabling a hook's onStop bit after a rental starts permanently blocks stopRent

A lender cannot stop a rental whose hook lost its `onStop` bit after the rental started. `_removeHooks` (src/policies/Stop.sol:194-240) reverts with `Shared_DisabledHook`. This requires an admin action. Evidence is analytic only.

### Severity

- **Impact**: Low: it depends on an admin configuration change.
- **Likelihood**: Low.
- **Source nodes**: `state-machine-boundaries`

### Remediation

Skip disabled hooks in `_removeHooks` instead of reverting.
