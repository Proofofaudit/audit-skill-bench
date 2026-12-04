# Trail of Bits skills: solo run on 2024-01-renft

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. Same skill set and order as the other cases:
entry-point-analyzer, audit-context-building (inline), secure-workflow-guide (report format below),
token-integration-analyzer, dimensional-analysis (inline; little arithmetic here), fp-check (standard verification).
Scope: src/scope.txt (12 files, repo root `smart-contracts/`). Artifacts: `out/`. PoC tests:
`work/smart-contracts/test/integration/ToBSolo.t.sol` (output `out/poc.txt`).

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted) | Stop.stopRent, Stop.stopRentBatch, Factory.deployRentalSafe, Factory.initializeRentalSafe (meant for delegatecall during Safe setup), Create2Deployer.deploy (salt must start with msg.sender) |
| Role-restricted | Create.validateOrder (SEAPORT), Guard.updateHookPath/updateHookStatus (GUARD_ADMIN), Admin.* (ADMIN_ADMIN), Kernel.executeAction (executor), grantRole/revokeRole (admin) |
| Contract-only | Storage/PaymentEscrow `permissioned` functions (Kernel-granted policies), Guard.checkTransaction (called by every rental Safe; no caller check, uses msg.sender as the safe), Reclaimer.reclaimRentalOrder (delegatecall from the rental Safe) |

## Step 1: Slither (69 results with the project's config)

Triage: reentrancy-no-eth in PaymentEscrow._settlePayment (callers are permissioned policies; reentry through a
token cannot pass `permissioned`), unchecked-transfer / divide-before-multiply in src/examples (out of scope),
uninitialized locals in Create (assigned before use), Create2Deployer locks ether (callvalue goes to the deployed
contract): all false positives or informational.

## Step 2: Special features

Upgradeability: Storage and PaymentEscrow are Proxiable modules upgraded through the Kernel (admin-only). Token
integration: arbitrary ERC20 payments, ERC721/ERC1155 rentals; push transfers on stop (L-01). External integration:
Gnosis Safe guard/module/fallback model and Seaport zone (H-01, M-01, M-05).

## Step 3: Visual inspection

Authorization map: the Guard is the only control between renter-signed Safe transactions and the rented tokens; the
Stop policy is the only module allowed to move them back. Both are reviewed below.

## Step 4: Security properties

- A rented token cannot leave the rental safe until stopRent: violated (H-01, fallback handler).
- The Stop module cannot be removed while a rental is active: violated (M-01).
- A stored rental order identifies exactly one safe: violated (M-02).
- Signed metadata binds every field in its declared type: violated (M-03).

## Step 5: Manual review areas

Front-running: Safe deployment nonce (M-04). Cryptography: EIP-712 encoding (M-03). DeFi: none.

## Findings (fp-check verdicts: TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Renter steals rented NFTs by setting the Safe fallback handler to the NFT contract | Guard.sol:195-298 |
| M-01 | Medium | Guard checks the wrong disableModule argument; renter can remove the Stop module | RentalConstants.sol:62, Guard.sol:255-264 |
| M-02 | Medium | Rental order hash omits rentalWallet; stopRent can target another safe | Signer.sol:162-190 |
| M-03 | Medium | EIP-712 hashes do not match declared types (orderType/emittedExtraData unsigned; malformed type strings) | Signer.sol:218-236, 339-404 |
| M-04 | Medium | deployRentalSafe can be blocked by pre-deploying the predictable Safe proxy | Factory.sol:138-193 |
| L-01 | Low | stopRent uses push transfers; a reverting or blacklisted recipient locks the rental | Reclaimer.sol:32-101, PaymentEscrow.sol |

H-01, M-01, M-02 and M-04 have passing Foundry PoCs. FALSE POSITIVE after fp-check: the Slither results listed in
Step 1; "anyone can stop a BASE order" (intended once expired); Create2Deployer front-running (salt bound to sender).

## Action plan

1. Block setFallbackHandler (and review other Safe self-calls) in the Guard.
2. Set gnosis_safe_disable_module_offset to 0x44.
3. Include rentalWallet in the rental order hash; encode all declared fields in OrderMetadata and fix the type strings.
4. Bind the Safe salt to msg.sender or to the owners, or tolerate an already-deployed proxy.

## Checklist

- [x] Slither triaged  - [x] Special features  - [x] Visual inspection  - [x] Properties tested in Foundry  - [x] Manual review
