# Security Review — MultiSigWallet / SignatureValidator

**Scope:** 2 files, 2 contracts (MultiSigWallet.sol, SignatureValidator.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 1 Medium · 1 Low · 1 Info

The protocol is an on-chain `m`-of-`n` multisig. Owners `submit` transactions, `approve` them (a per-tx running `approvalCount`), and `execute` once `approvalCount >= threshold`. Owner-set and threshold changes are `onlySelf`, so they must themselves pass through a multisig transaction. The wallet holds native ETH. The tracked total is each transaction's `approvalCount`; the invariant that must hold is that an executed transaction carries at least `threshold` approvals from *current* owners.

## Systemic observations

Approval bookkeeping is a running counter not reconciled with owner-set membership, and the `SignatureValidator` library the contract imports is never actually invoked.

## M-1. `removeOwner` leaves the removed owner's approvals counted, lowering the effective threshold

**Description:**

`approve` increments `transactions[txId].approvalCount` and records `approved[txId][owner]` (MultiSigWallet.sol:84). `removeOwner` clears `isOwner` and prunes the `owners` array (MultiSigWallet.sol:112) but never decrements `approvalCount` for the removed owner's outstanding approvals, nor clears their `approved[txId][...]` entries. A pending transaction therefore keeps approvals contributed by addresses that are no longer owners, so `execute` can reach `threshold` with fewer than `threshold` current owners actually in favor.

Attack path: 1. Owners A and B approve a pending transfer; `approvalCount = 2`, `threshold = 2`. 2. A multisig action removes B. 3. The remaining owner A calls `execute`; `approvalCount` is still 2 ≥ threshold, so the transaction executes with only one current owner's approval.

Impact: the real approval threshold is silently reduced, weakening the core security guarantee of the multisig. Medium (requires an owner removal while approvals are outstanding).

**Recommended Mitigation:**

On `removeOwner`, iterate outstanding non-executed transactions to decrement `approvalCount` where `approved[txId][owner]` is true (or recompute `approvalCount` from current owners at `execute` time).

**Fix review:**

## L-1. `SignatureValidator` is imported and `using`-bound but never called

**Description:**

`MultiSigWallet` declares `using SignatureValidator for bytes32` but no code path calls `recoverSigner`, `isValidSignatureNow`, or any library function; approvals are purely on-chain. The entire `SignatureValidator` library (including `splitSignature`) is dead code relative to this wallet, which is misleading and enlarges the attack surface if later wired in without a nonce/domain scheme.

**Recommended Mitigation:**

Remove the unused import/library, or implement the intended off-chain signature approval flow with replay protection.

**Fix review:**

## I-1. `execute` makes an external call that can re-enter other approved transactions

**Description:**

`execute` sets `t.executed = true` before the call (good CEI) but the call target can re-enter `execute` for any *other* already-approved transaction. Each such transaction is independently approved, so this does not bypass approvals, but a batch of pre-approved transactions can be chained in one outer call in an order the owners may not expect.

**Recommended Mitigation:**

Add a `nonReentrant` guard to `execute` if atomic one-at-a-time execution is intended.

**Fix review:**

## Unverified leads

- `MultiSigWallet.nonce` — incremented in `execute` but never used in any digest or check; appears vestigial, possibly intended for an off-chain signature scheme that was not implemented.
