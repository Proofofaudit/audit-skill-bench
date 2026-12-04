# ZeroSkills report: autonomous-audit case-009

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/MultiSigWallet.sol`, `src/SignatureValidator.sol`, `src/interfaces/IMultiSig.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Transaction[]` struct array, nested approval mapping, `owners` array with swap-and-pop. Inline assembly in `splitSignature` (memory only). |
| symmetry-sniper | PASS | Pairs: `approve`/`revoke`, `addOwner`/`removeOwner`, `submit`/`execute`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

Storage writers: `submit` (push), `approve`/`revoke` (`approved[txId][owner]`, `approvalCount`), `execute` (`executed`, `nonce`), `addOwner`/`removeOwner` (`isOwner`, `owners`), `changeThreshold`. The assembly in `splitSignature` reads memory only; no `sstore`. No proxy.

## Findings

### [H-1] `removeOwner` leaves the removed owner's approvals counted in `approvalCount` (slot-sleuth phase 5, stale auxiliary state / symmetry-sniper addOwner-removeOwner diff)

- File: `MultiSigWallet.sol`, lines 73-99 and 109-121, functions `approve`, `execute`, `removeOwner`
- `approvalCount` is a cached counter. `removeOwner` clears `isOwner` but never decrements `approvalCount` of pending transactions the owner approved, and `approved[txId][owner]` stays true. The removed owner can no longer `revoke` (`onlyOwner`). `execute` compares only the cached count against `threshold`.
- Exploit: owners A, B, C with threshold 2. Owner C approves a malicious transaction, then is removed (e.g. because they are compromised). Their approval still counts, so a single remaining owner's approval is enough to execute it. If C is re-added later, `approve` reverts with `AlreadyApproved`, but the stale vote still counts.
- Impact: transactions execute with fewer approvals from current owners than the threshold requires.
- Fix: count approvals at execution by iterating current `owners` and checking `approved[txId][o]`.

### [M-1] Lowering the threshold or removing owners makes old pending transactions executable (symmetry-sniper, state diff)

- File: `MultiSigWallet.sol`, lines 90-99 and 123-127, functions `execute`, `changeThreshold`
- Pending transactions carry no expiry and are checked against the threshold current at execution time. A transaction that gathered too few approvals years ago becomes executable once the threshold is lowered. `nonce` is incremented but never used for ordering or invalidation.
- Impact: stale, possibly abandoned, proposals can be executed by any single owner after a governance change.
- Fix: snapshot the threshold at submission or add expiry / cancellation.

### [L-1] `revoke` does not bounds-check `txId`

- File: `MultiSigWallet.sol`, lines 82-88, function `revoke`
- Unlike `approve`, `revoke` indexes `transactions[txId]` without the `InvalidTransaction` check, so it fails with a panic instead of the custom error. No state impact.

### [L-2] `SignatureValidator` is imported but unused; `recoverSigner` signs raw digests without domain separation

- File: `SignatureValidator.sol`, lines 9-33
- The library is attached with `using` but never called. If later used, `isValidSignatureNow` over an `toEthSignedMessageHash` of an arbitrary digest has no chain or contract binding.
