# Security Review — Vesting (case-02)

**Scope:** 1 file, 1 contract (`Vesting`)
**Method:** accounting-first review across 12 attack lenses (sequential-lens fallback)
**Findings:** 0 High · 1 Medium · 1 Low · 0 Info

An ETH time-lock. A user deposits ETH via `deposit()`, which credits `balances[msg.sender]` and, on the first deposit, sets `releaseTime[msg.sender]` to one week out. After the lock expires the user calls `processRelease` to send up to their balance to a recipient. The accounting is per-user and symmetric: the balance is decremented before the external send, and the sufficient-balance check reads the same `msg.sender` it debits, so no actor can move another actor's funds. The defect is in how the recipient address is decoded, not in the balance accounting.

## Money map (summary)

- Assets: ETH held by the contract.
- Tracked totals: `balances[user]` (+ in `deposit`, − in `processRelease`), `releaseTime[user]` (set-once per user).
- Invariant: `Σ balances[user] <= address(this).balance` — holds; each release decrements the sender's balance by exactly the amount sent, before the transfer (CEI respected, no reentrancy leak).
- Lifecycle: `deposit → wait 1 week → processRelease`.
- Cohort: each depositor is isolated; there is no last-out shortfall.

## Findings

### M-1. `processRelease` mis-decodes the recipient from raw calldata, bricking `processReleaseForMyself` and forcing hand-crafted calldata

**Description:**

`Vesting::processRelease(uint256 _amount, address)` ignores its declared `address` parameter and instead derives the recipient from raw calldata: `_recipient := shr(96, calldataload(36))`. Offset 36 is the word where the second ABI argument sits, but an ABI-encoded `address` is right-aligned (12 zero bytes then 20 address bytes), so `shr(96, …)` shifts the real address bytes out and yields a corrupted value.

The documented entry point `processReleaseForMyself(uint256)` calls `processRelease(_amount, msg.sender)` as an internal call, which does not build new calldata — the assembly reads `processReleaseForMyself`'s own calldata, whose bytes at offset 36 are past the end (`[selector(4)][_amount(32)]` = 36 bytes) and read as zero. `_recipient` becomes `address(0)` and the call reverts on `"Invalid recipient"`. The intended self-release path is therefore unusable, and funds are only withdrawable by a user who hand-crafts calldata placing a left-aligned address at byte offset 36.

No cross-user theft exists (the debit and the balance check both key on `msg.sender`), so this is a broken-core-function / usability-trap defect, not a drain. Funds are recoverable by a sophisticated caller, which caps the severity at Medium.

**Recommended Mitigation:**

Use the declared parameter: `address _recipient` in the signature and delete the assembly block, or if packed decoding is intended, read it as `calldataload(36)` without the `shr(96, …)` shift so a normally ABI-encoded address is recovered intact.

**Fix review:**

### L-1. No zero-amount / zero-balance guard beyond recipient check

**Description:**

`processRelease` allows `_amount == 0` once the recipient decode is fixed; a zero-value send succeeds and emits `Released`, which is cosmetic noise rather than a loss. Minor.

**Recommended Mitigation:**

Add `require(_amount > 0)` if zero-value releases are undesirable.

**Fix review:**

## Unverified leads

- `Vesting::deposit` — `releaseTime` is set only on the first deposit, so later top-ups inherit the original (possibly already-expired) unlock. Intended for a simple lock; noted in case a per-deposit lock was expected.
