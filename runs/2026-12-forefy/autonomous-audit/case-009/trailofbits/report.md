# Trail of Bits skills: solo run on forefy autonomous-audit case-009

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | MultiSigWallet.receive |
| Role-restricted | MultiSigWallet.submit, approve, revoke, execute (isOwner) |
| Restricted (review required) | MultiSigWallet.addOwner, removeOwner, changeThreshold (onlySelf, reached through execute) |
| Contract-only | addOwner, removeOwner, changeThreshold (msg.sender == address(this)) |

## Step 1: Slither (20 results, 100 detectors, 7 contracts)

Triage: reentrancy-events/low-level call in execute (FP, executed is set before the call), costly-loop in removeOwner (informational, bounded by owner count), OZ Math/Strings detectors (library, FP), missing-inheritance of IMultiSig, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Signatures: SignatureValidator library is imported but no wallet function uses signatures.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: governance functions are onlySelf. vars-and-auth: approvalCount is written by approve/revoke only; removeOwner changes isOwner without touching any pending approvalCount.

## Step 4: Security properties

- A transaction executes only with `threshold` approvals from current owners: violated (removed owners' approvals still count).
- Each owner can withdraw its own approval until execution: violated for an owner who has been removed.
- Each transaction executes at most once: holds.
- threshold <= owners.length: holds.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: an approved transaction can be executed by any owner at any time; no expiry. No oracle or randomness.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Approvals of removed owners keep counting toward the threshold | src/MultiSigWallet.sol:73-99, 109-121 (`removeOwner, execute`) |
| L-01 | Low | Pending transactions never expire and survive owner and threshold changes | src/MultiSigWallet.sol:67-99 (`submit, execute`) |
| I-01 | Informational | revoke does not bounds-check txId | src/MultiSigWallet.sol:82-88 (`revoke`) |
| I-02 | Informational | SignatureValidator is unused and splitSignature does not normalise v or check s | src/SignatureValidator.sol:35-42 (`splitSignature`) |

### H-01: Approvals of removed owners keep counting toward the threshold

Severity: High. Location: src/MultiSigWallet.sol:73-99, 109-121, `removeOwner, execute`.

approvalCount is a stored counter. removeOwner sets isOwner[owner] = false but does not decrement approvalCount on pending transactions or clear approved[][owner]. A removed (for example compromised) owner's approvals stay valid, and it can no longer revoke them because revoke is onlyOwner. Pending malicious transactions it approved can still reach the threshold with fewer current owners than required. If the address is re-added, its old approvals are also still in place.

Recommendation: Count approvals from current owners at execution time (loop over owners), or invalidate pending approvals on owner changes.

### L-01: Pending transactions never expire and survive owner and threshold changes

Severity: Low. Location: src/MultiSigWallet.sol:67-99, `submit, execute`.

Transactions have no deadline and are not bound to the owner set or nonce at approval time. An old transaction that gathered approvals under a previous configuration can be executed much later. `nonce` is incremented but never used.

Recommendation: Add an expiry and bind approvals to a configuration nonce.

### I-01: revoke does not bounds-check txId

Severity: Informational. Location: src/MultiSigWallet.sol:82-88, `revoke`.

revoke and execute index transactions[txId] without the explicit check approve has, so invalid ids revert with a panic instead of InvalidTransaction.

Recommendation: Add the same txId check.

### I-02: SignatureValidator is unused and splitSignature does not normalise v or check s

Severity: Informational. Location: src/SignatureValidator.sol:35-42, `splitSignature`.

The library is imported but not used. splitSignature returns raw v (0/1 not mapped to 27/28) and does no malleability check, so a future use with ecrecover would be unsafe.

Recommendation: Remove the library or use OZ ECDSA.tryRecover.

## fp-check: FALSE POSITIVE

- Reentrancy in execute: t.executed is set before the external call.
- removeOwner loop gas: bounded by the owner count controlled by the wallet itself.

## fp-check summary

4 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Count approvals from current owners at execution time (loop over owners), or invalidate pending approvals on owner changes.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
