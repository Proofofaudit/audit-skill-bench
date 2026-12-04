# QuillShield BSA Audit: case-08 (Vesting, ERC20)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: Vesting
Type: Token vesting (DeFi-lite)
States: before cliff -> linear vesting (start..start+duration) -> fully vested
Key Invariants:
  - released <= vestedAmount() <= balance + released
  - vestedAmount() is monotonic in time
  - tokens only go to beneficiary
Privileged Roles: none (beneficiary fixed)
Value Entry/Exit Points: token funding in; release() out to beneficiary
```

Engines: ETE Yes, ACTE Lite, SITE Lite. Layers: Input & Arithmetic, State Invariant (monotonic vested/released), External Call (SafeERC20, weird tokens), Semantic Guard. Reentrancy: `released` updated before transfer. Oracle, Proxy, Signature, DoS: N/A.

## Phase 2: Threat Modeling

- ETE: only exit is `release()` to the fixed beneficiary; anyone may trigger it, which only moves vested tokens to the beneficiary.
- ACTE (lite): no privileged functions. No escalation path.
- Invariant `released <= vestedAmount()`: holds for standard tokens because `vestedAmount` adds `released` back to the balance. It breaks if the balance drops outside `release()` (negative rebase / fee or burn by token) → `releasableAmount()` underflows (F-2).
- Input: constructor accepts `_duration = 0`, `_cliff > _duration`, `_token = 0`; checked arithmetic prevents silent errors (F-1).

No Critical/High findings.

## Findings

### [F-1] Constructor parameters not validated
Severity: Low  |  Confidence: 20%
Location: src/Contract.sol#L16-L23, constructor
Root Cause: No checks for `_duration > 0`, `_cliff <= _duration`, `_token != 0`, or `_start` sanity. A cliff past `start + duration` turns linear vesting into a single unlock at the cliff; a zero token address bricks the contract.

### [F-2] Negative-rebasing or balance-reducing tokens make release() revert
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L33-L46, vestedAmount() / releasableAmount()
Root Cause: Vesting is computed from `balanceOf(this) + released`. If the token balance falls outside `release()` (negative rebase, admin burn), `vestedAmount() - released` can underflow and `release()` reverts until the balance recovers.

### [F-3] Permissionless release() timing
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L25-L31, release()
Root Cause: Anyone can trigger transfers to the beneficiary at any time; harmless for value but removes the beneficiary's control over timing (tax or accounting events).

### [F-4] No revocation or beneficiary change
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L9-L14, state
Root Cause: Beneficiary is fixed with no revocation or recovery; tokens are lost if the beneficiary key is lost or the beneficiary cannot receive the token (blacklist).

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | Low | 20% | n/a |
| F-2 | Low | 15% | n/a |
| F-3 | Low | 10% | n/a |
| F-4 | Low | 10% | n/a |
