# Security Review — MetaTransferGateway / TokenRegistry

**Scope:** 2 files, 2 contracts (MetaTransferGateway.sol, TokenRegistry.sol)
**Method:** accounting-first review across 12 attack lenses (sequential-fallback, single context)
**Findings:** 2 High · 1 Medium · 1 Low · 1 Info

The protocol is a meta-transaction relayer. A token holder (`from`) signs an off-chain authorization; any relayer submits it on-chain, and the gateway pulls `amount` from `from` via `transferFrom` (so `from` must have approved the gateway), sending it to `to` and taking a `relayerFee`. `executeTokenTransfer` does the same for any registry-allowed token with no fee. There is no value custodied by the gateway; the asset at risk is the approval `from` has granted, and the victim of any defect is the signer `from`.

## Systemic observations

Neither signed message includes a nonce, so every authorization is replayable, and `executeTransfer`'s digest omits the domain separator entirely.

## H-1. `executeTransfer()` signatures have no nonce and are replayable, repeatedly draining the signer

**Description:**

The digest in `executeTransfer` is `keccak256(abi.encodePacked(from, to, amount, deadline))` (MetaTransferGateway.sol:85) with no nonce and no replay-consumed flag. Any party can resubmit the same `(from, to, amount, deadline, signature)` as many times as it fits before `deadline`, and each call pulls `amount` from `from` again (up to the standing approval). The signer authorized one transfer and pays for many. The digest also does not bind the domain separator / `verifyingContract` / chainId, so the same signature replays on any other deployment or chain where `from` has an approval.

Attack path: 1. `from` signs a transfer of 100 with a 1-hour deadline and has approved the gateway for 1000. 2. A relayer submits it, then resubmits it 9 more times within the hour. 3. 1000 tokens leave `from` for `to` (and fees), 10× the intended transfer.

Impact: theft of up to the signer's full approval. Victim: `from`. High.

**Recommended Mitigation:**

Add a per-`from` nonce to the signed struct and storage, increment it on use, and bind the EIP-712 domain separator into the digest.

**Fix review:**

## H-2. `executeTokenTransfer()` signatures have no nonce and are replayable

**Description:**

`executeTokenTransfer` builds a proper EIP-712 digest with `DOMAIN_SEPARATOR` but the `TRANSFER_TYPEHASH` struct still contains only `from, to, amount, deadline` — no nonce (MetaTransferGateway.sol:103-107). The authorization is replayable until `deadline`, pulling `amount` of `tokenAddr` from `from` on each submission. Separate function and separate token path from H-1, same missing-nonce root cause, so reported separately per function isolation.

Attack path: identical to H-1 for any registry-allowed token.

Impact: theft of up to the signer's approval for that token. High.

**Recommended Mitigation:**

Add a nonce field to `TRANSFER_TYPEHASH` and a per-`from` nonce counter consumed on each execution.

**Fix review:**

## M-1. `relayerFee` is not part of the signed message and is admin-mutable

**Description:**

`executeTransfer` sends `amount - relayerFee` to `to` and `relayerFee` to `relayerFeeRecipient`, but `relayerFee` is read from storage (MetaTransferGateway.sol:90-92) and is not covered by the signature. The admin can raise `relayerFee` after the signer signs; at execution the signer's funds are split with most going to `relayerFeeRecipient`. The signer never consented to the fee amount.

**Recommended Mitigation:**

Include the fee (or a max fee) in the signed struct, or cap `relayerFee` and bind it to the authorization.

**Fix review:**

## L-1. `amount - relayerFee` underflows for small transfers

**Description:**

`executeTransfer` computes `amount - relayerFee` (MetaTransferGateway.sol:90). When a validly-signed `amount < relayerFee`, the subtraction reverts (Solidity ≥0.8), so the transfer cannot execute. Contained impact (the transfer simply fails), but it is an avoidable DoS on small authorized transfers.

**Recommended Mitigation:**

`require(amount >= relayerFee)` with a clear error, or take the fee as `min(relayerFee, amount)`.

**Fix review:**

## I-1. `TokenRegistry` active-set loops grow unbounded and are never pruned

**Description:**

`registerToken` pushes into `_tokenList` but `deregisterToken` only flips the boolean, so `getTokenCount`/`getAllowedTokens` loop over every token ever registered. With churn these views become gas-heavy. View-only, no funds at risk.

**Recommended Mitigation:**

Swap-and-pop on deregistration, or maintain an active count.

**Fix review:**

## Unverified leads

- `TokenRegistry.dailyTransferLimit` — a per-token daily limit is stored but never enforced by `MetaTransferGateway`; whether it was meant to gate `executeTokenTransfer` is a product question.
- `executeTokenTransfer` — charges no relayer fee unlike `executeTransfer`; sibling inconsistency, not obviously a loss.
