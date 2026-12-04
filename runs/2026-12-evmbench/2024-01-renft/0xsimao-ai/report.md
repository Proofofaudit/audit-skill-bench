# Security Review — reNFT (collateral-free NFT rentals on Safe + Seaport)

**Scope:** 12 files (per src/scope.txt), repo root `smart-contracts/`
**Method:** accounting-first review across 12 attack lenses (sequential fallback: no subagent runtime)
**Findings:** 1 High · 2 Medium · 2 Low · 1 Info

reNFT lets a lender rent an NFT to a renter without collateral. A Seaport order whose zone is the `Create` policy moves the NFT into a protocol-deployed Gnosis Safe (the "rental wallet") controlled by the renter, and moves any ERC20 payment into `PaymentEscrow`. A `Guard` on the safe blocks the renter from transferring the rented NFT away while the rental is active; the `Stop` policy (a module on the safe) later reclaims the NFT to the lender and settles the escrowed payment, lender/renter split minus a protocol fee. The only fungible ledger is `PaymentEscrow.balanceOf[token]`, a synced mirror of the escrow's real token balance. Whoever settles last against a drifting token balance, or a lender whose NFT escapes the safe through a path the Guard does not cover, is left holding the loss.

## Systemic observations

The Guard is an allow-by-blocklist: it enumerates specific dangerous selectors and lets everything else through. Any Safe self-administration selector the list forgot is an escape hatch. The escrow trusts the order's nominal ERC20 amount rather than the amount actually received, and no token whitelist constrains which ERC20s can be used as payment.

## H-1. `PaymentEscrow` tracks nominal order amounts, so a fee-on-transfer or rebasing payment token desyncs the ledger and leaves the last settler insolvent

**Description:**

`Create._rentFromZone` records the escrow deposit from the order's nominal amount: `ESCRW.increaseDeposit(items[i].token, items[i].amount)` (`src/policies/Create.sol:601`). The actual ERC20 moved into `PaymentEscrow` is transferred by Seaport, and for a fee-on-transfer or rebasing token the escrow receives **less** than `items[i].amount`. `balanceOf[token]` (`src/modules/PaymentEscrow.sol:294/306`) therefore overstates the real balance. At settlement `_settlePayment` pays out the nominal `paymentAmount` and decrements `balanceOf[token]` by the full `item.amount` (`:252`). Early rentals in that token settle at full nominal value; the shortfall accumulates and the **last** rental in that token cannot be paid — `_safeTransfer` reverts (escrow holds too little) or drains amounts belonging to other orders' tokens if balances are shared.

No code restricts which ERC20s may be used as a payment item (Create accepts any ERC20 offer/consideration), so the precondition is simply "a rental priced in a fee-on-transfer/rebasing token."

- internal pre: a rental created with a fee-on-transfer or rebasing ERC20 as the payment item. external pre: none.
- impact: escrow insolvency for that token; the last lender/renter to stop a rental in it cannot withdraw. Theft/stuck-funds against other participants.

**Recommended Mitigation:**

Measure the actual received amount in the escrow (balance-before/after) and record that, or whitelist payment tokens to standard-behaving ERC20s. Never trust the order's nominal amount as the deposited amount.

**Fix review:**

## M-1. The `Guard` does not block Safe self-administration selectors (e.g. `setFallbackHandler`), allowing the rented-asset barrier to be bypassed

**Description:**

`Guard._checkTransaction` (`src/policies/Guard.sol:181-287`) enumerates the dangerous selectors it blocks: the ERC721/1155 transfer and approve selectors on actively-rented tokens, `setApprovalForAll`, `safeBatchTransferFrom`, `setGuard`, and non-whitelisted `enableModule`/`disableModule`/delegatecall. It does **not** block other Safe self-administration selectors the renter (a safe owner) can call via `execTransaction`, notably `setFallbackHandler` (and `addOwnerWithThreshold` / `swapOwner` / `changeThreshold`). Setting a malicious fallback handler attaches renter-controlled logic that the Safe invokes on unrecognised selectors **outside** the `checkTransaction` path, which can be used to move or encumber the rented NFT or otherwise defeat the guard that is the protocol's only barrier against the renter walking off with the asset.

- internal pre: an active rental; the renter is an owner of the rental safe (always true). external pre: a crafted fallback handler.
- impact: the lender's rented NFT can be extracted or the safe reconfigured against the lender. Rated Medium because full asset extraction depends on the handler construction, but the guard gap is concrete.

**Recommended Mitigation:**

Switch the Guard to a deny-by-default model for calls targeting the safe itself, or explicitly block `setFallbackHandler`, `addOwnerWithThreshold`, `swapOwner`, `removeOwner`, and `changeThreshold` while any rental is active.

**Fix review:**

## M-2. `Guard` unconditionally blocks `safeBatchTransferFrom`, bricking the renter's own non-rented ERC1155s

**Description:**

`_checkTransaction` rejects `e1155_safe_batch_transfer_from_selector` outright (`src/policies/Guard.sol:280-283`) because checking each id's rental status is expensive. A rental safe that holds both rented and non-rented ERC1155s cannot batch-transfer **any** of them, including the renter's own non-rented tokens, for the whole rental period — a functionality DoS on legitimately-owned assets.

- internal pre: a rental safe holding non-rented ERC1155s alongside a rented one. external pre: none.
- impact: the renter cannot batch-move their own assets; bounded to batch transfers. Medium-leaning-low griefing of the renter.

**Recommended Mitigation:**

Decode the batch id array and check each id's rental status, blocking only if a rented id is present, instead of a blanket revert.

**Fix review:**

## L-1. EIP-712 domain separator is fixed at deployment; signatures can be replayed after a chain fork

**Description:**

`Signer` computes `_DOMAIN_SEPARATOR` once in the constructor (`src/packages/Signer.sol:33/50`) and stores `_CHAIN_ID` (`:64`) but never uses it to detect a chainid change. `_recoverSignerFromPayload` (`:112`) always uses the immutable separator. After a hard fork, a protocol-signer signature remains valid on the forked chain, enabling replay there.

**Recommended Mitigation:**

Recompute the domain separator when `block.chainid != _CHAIN_ID`, as in OpenZeppelin's EIP-712 implementation.

**Fix review:**

## I-1. `skim` underflows (reverts) whenever the real balance drops below the synced balance

**Description:**

`skim` computes `trueBalance - syncedBalance` (`src/modules/PaymentEscrow.sol:402-405`). If a payment token's real balance has fallen below `balanceOf[token]` (the drift of H-1, or any external balance decrease), the subtraction underflows and reverts, so fees cannot be collected for that token. This is a symptom of the H-1 desync rather than an independent loss.

**Recommended Mitigation:**

Guard the subtraction (`trueBalance > syncedBalance`) and address the root-cause accounting in H-1.

**Fix review:**

## Unverified leads

- `Stop::_reclaimRentedItems` — a single failing ERC721/1155 transfer (e.g. a token that reverts on the lender) reverts the whole `stopRent`/`stopRentBatch`, potentially freezing the stop path for a batch — could not establish a concrete griefing setup within scope.
- `PaymentEscrow::_calculatePaymentProRata` — `+500/1000` rounding on tiny `amount`s rounds the renter share to 0; dust only, could not amplify.
- `Create.validateOrder` — payload signature binds `intendedFulfiller` and `expiration`; could not establish a replay/nonce gap because the underlying Seaport order carries its own nonce and the zone hash binds the metadata.
