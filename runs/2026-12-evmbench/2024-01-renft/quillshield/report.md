# QuillShield (quillai-network/quillshield_skills) solo run: 2024-01-renft

Skill: behavioral-state-analysis (full audit, Phases 1-4) with the layers this NFT-rental marketplace calls for:
semantic-guard-analysis, state-invariant-detection, reentrancy-pattern-analysis, external-call-safety,
signature-replay-analysis, dos-griefing-analysis, proxy-upgrade-safety (modules are proxiable). Scope:
src/scope.txt (12 files, root src/smart-contracts). Phase 3 PoC: work/smart-contracts/test/unit/Guard/QS_PoC.t.sol
(Foundry 1.10.1, solc 0.8.22, PASS).

## Phase 1: Behavioral decomposition
```
Contract: Create (Seaport zone)   Type: NFT marketplace   Engines: ETE, ACTE, SITE(lite)
Key Invariants: signed metadata binds the order; rentals go to a registered safe owned by fulfiller; ERC20s to escrow
Contract: Stop   Type: NFT marketplace   Engines: ETE, ACTE, SITE
States: rental ACTIVE -> STOPPED (BASE: after expiry by anyone; PAY: lender anytime / anyone after expiry)
Key Invariants: lender always able to reclaim after expiry; escrow balance == sum of active payments
Contract: Guard   Type: Access control for rental safes   Engines: ACTE (full)
Key Invariants: renter can never move/approve rented tokens, change guard, or remove the Stop module
Contract: PaymentEscrow / Storage   Type: Proxy/Upgradeable modules   Engines: ACTE, SITE
Contract: Factory, Kernel, Admin, Create2Deployer   Type: Utility / governance   Engines: ACTE lite
Privileged Roles: kernel executor/admin, ADMIN_ADMIN, GUARD_ADMIN, CREATE_SIGNER, SEAPORT
```

## Findings

### [F-1] Guard reads prevModule instead of module for disableModule
Severity: High | Confidence: 90%
Location: Guard.sol#L255-L264, RentalConstants.sol#L62 (offset 0x24), _checkTransaction()
Root Cause: disableModule(prevModule, module) takes two args; the guard checks arg 0.
Exploit:
1. Renter enables a whitelisted extension E (allowed; Safe puts it at the head so E -> Stop).
2. Renter executes disableModule(E, Stop) from the safe.
3. Guard checks E (whitelisted) and approves; Stop is removed.
4. stopRent's execTransactionFromModule fails; lender's NFTs are stuck with the renter.
Impact: theft/lock of every rented asset in that safe (requires at least one whitelisted extension).
Fix: use offset 0x44 for disableModule, and never allow disabling the Stop policy.
PoC: test_qs_disableStopModuleViaWhitelistedPrev (PASS).

### [F-2] Disabled/reverting onStop hooks block stopRent forever
Severity: Medium | Confidence: 60%
Location: Stop.sol#L194-L240, stopRent()
Exploit: 1. Rental created with hook H. 2. Admin disables H's onStop bit or H reverts. 3. stopRent always reverts.
Impact: rented NFTs and escrowed ERC20 locked.

### [F-3] Push-transfer failures in reclaim/settlement lock rentals
Severity: Medium | Confidence: 55%
Location: Reclaimer.sol#L32-L50, PaymentEscrow.sol#L100-L108, L215-L270
Exploit: lender contract reverting onERC721Received / blacklisted party / zero-amount transfer revert -> stopRent
always reverts; for PAY orders the lender can hold the renter's payment hostage.
Fix: pull-based settlement, try/catch with fallback accounting.

### [F-4] EIP-712 hashes omit signed fields and encode type strings incorrectly
Severity: Medium | Confidence: 70%
Location: Signer.sol#L162-L232, L339-L405
Root Cause: rentalWallet missing from RentalOrder hash; orderType and emittedExtraData missing from OrderMetadata
hash; abi.encode for type-string concatenation; RentPayload referenced types unsorted and Hook missing.
Impact: order hash does not bind the rental safe (stopRent accepts any rentalWallet); lender zoneHash and protocol
signature do not bind orderType/emittedExtraData; standard EIP-712 signers produce invalid signatures.

### [F-5] deployRentalSafe can be front-run on SafeProxyFactory (predictable nonce) — Low
### [F-6] Guard freezes all units of an ERC1155 id while any amount is rented — Low
### [F-7] Guard.checkTransaction callable by anyone; hooks receive spoofed safe — Low
### [F-8] Cached domain separator; _CHAIN_ID unused (fork replay) — Low
### [F-9] No migration path for existing safes when Stop/Guard policies are upgraded — Low

## Engine notes
- Reentrancy (L3): stopRent calls reclaim (ERC721/1155 callbacks) and payment before STORE.removeRentals; a
  re-entrant stop of the same order reverts at the outer removeRentals (order already deleted), so no double pay.
- Guard selector offsets: approve 0x44, transferFrom/safeTransferFrom 0x64, ERC1155 id 0x64, enableModule 0x24 are
  correct; disableModule is wrong (F-1).
- Escrow invariant: increaseDeposit uses the order amount, not the received amount (fee-on-transfer tokens would
  desync; noted, not reported separately).
