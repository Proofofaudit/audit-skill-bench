# Security Review — Airdrop (case-03)

**Scope:** 1 file, 1 contract (`Airdrop`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 2 Medium · 1 Low · 0 Info

A one-shot ERC-20 airdrop. Addresses call `register()` while `block.timestamp <= registrationDeadline` and pass an external `IEligible.isEligible` gate; the deployer is auto-registered in the constructor. After the deadline, anyone calls `distribute()` once, which reads the contract's live token balance, divides it equally among all participants, and transfers each their equal share in a loop. The money model is simple: the whole token balance is split pro-rata by head count, so the attack surface is the participant set (who gets counted) and the pay-out loop (can it be blocked, does it leave residue).

## Money map (summary)

- Assets: the airdrop ERC-20, held as `token.balanceOf(address(this))` (untracked live balance — the sole distribution source).
- Tracked totals: `participants[]` (push-only), `registered[user]` (set-once), `distributed` (one-shot flag).
- Invariant: each registered participant receives `balance / participants.length`; residue `balance % participants.length` has no owner.
- Lifecycle: `register (until deadline) → distribute (after deadline, once)`.
- Cohorts: honest eligible participants vs. a sybil who controls many eligible addresses.

## Findings

### M-1. `distribute()` is a single loop that reverts if any one `token.transfer` fails, permanently blocking the airdrop

**Description:**

`Airdrop::distribute()` iterates every participant and calls `require(token.transfer(participants[i], amountPerParticipant), "Transfer failed")`. Because `distributed` is set inside the same transaction, a single failing transfer reverts the whole call and also reverts the flag, so the airdrop can never complete. If the configured token reverts or returns `false` for any recipient — a blacklistable token (USDC/USDT-style) with one blacklisted participant, or a participant address that cannot receive — the entire distribution is bricked and all tokens are stuck. The victim is every honest participant. A griefer who can get one address blacklisted (or who registers a known-blacklisted address) can deny the whole airdrop.

**Recommended Mitigation:**

Use a pull pattern (record each participant's claim and let them withdraw individually) instead of a push loop, so one bad recipient cannot block the others.

**Fix review:**

### M-2. `register()` has no sybil resistance, so an attacker controlling many eligible addresses captures a disproportionate share

**Description:**

`register()` is permissionless aside from the `IEligible.isEligible` check and grants each distinct address an equal `balance / totalParticipants` share. Nothing bounds how many addresses one actor registers. If `isEligible` admits any address an attacker can create (e.g. a per-address check that is cheap to satisfy, or a gate the attacker can mint into), the attacker registers N addresses and collects N equal shares, diluting every honest participant pro-rata. Whether this is reachable depends entirely on the external `eligible` contract; against a strict allow-list it is not exploitable, which is why it is Medium rather than High.

**Recommended Mitigation:**

Bind entitlement to a sybil-resistant property (staked amount, verified identity, or a fixed allow-list snapshot) rather than to a raw address count; or weight shares by a per-address eligible amount.

**Fix review:**

### L-1. Integer division in `distribute()` locks the remainder permanently

**Description:**

`amountPerParticipant = balance / totalParticipants` truncates, and the remainder `balance % totalParticipants` is never transferred or recoverable — there is no sweep path and `distributed` blocks a second call. The stuck amount is at most `totalParticipants - 1` wei of the token, so the impact is dust unless the token has very low decimals and few participants.

**Recommended Mitigation:**

Send the remainder to a designated address (e.g. the first participant or a treasury), or add an owner sweep for the residual after distribution.

**Fix review:**

## Unverified leads

- `Airdrop::register` — the constructor calls `register()` for the deployer before any eligibility context may be configured; if `eligible` returns `false` for the deployer at deploy time the constructor reverts. Deployment-time concern only.
