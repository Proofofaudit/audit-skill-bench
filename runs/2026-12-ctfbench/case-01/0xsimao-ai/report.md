# Security Review — SimpleToken (case-01)

**Scope:** 1 file, 1 contract (`SimpleToken`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 0 Medium · 0 Low · 1 Info

A fixed-supply ERC-20. The entire supply is minted to the deployer in the constructor; there is no `mint`/`burn` path, so `totalSupply` is immutable and `Σ balanceOf == totalSupply` holds by construction. Tokens only move between holders via `_transfer`, which decrements the sender and increments the receiver by the same value under a sufficient-balance check. There is no protocol treasury, no yield, and no cohort that can be left holding a loss — the money map has no tracked total that can desync from a balance.

## Money map (summary)

- Assets: the token itself; no ETH, no external token custody.
- Tracked totals: `totalSupply` (write-once in constructor), `balanceOf` (±, symmetric in `_transfer`), `allowance` (set in `approve`, decremented in `transferFrom`).
- Invariant: `Σ balanceOf == totalSupply` — preserved: every `_transfer` moves `_value` out of one balance and into another; Solidity ≥0.8 reverts on the underflow that an over-transfer would require.
- Lifecycles: `approve → transferFrom`, `transfer`. No deposit/withdraw/accrue.
- Cohorts: token holders only; no last-out actor.

## Findings

### I-1. `approve()` is vulnerable to the standard ERC-20 allowance race

**Description:**

`SimpleToken::approve()` overwrites `allowance[msg.sender][_spender]` with the new value with no compare-and-set. A spender who is watching the mempool can spend the old allowance and then the new one across an approval change (the well-known ERC-20 approve front-running pattern). This is an accepted ERC-20 limitation rather than a protocol accounting defect, and it harms only an owner who re-approves a spender they have already approved. Reported for completeness.

**Recommended Mitigation:**

Offer `increaseAllowance`/`decreaseAllowance`, or document that users must set an allowance to zero before setting a new non-zero value.

**Fix review:**

## Unverified leads

None. The transfer/allowance accounting is symmetric and no value leaves the contract untracked.
