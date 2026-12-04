# QuillShield BSA Audit — autonomous-audit case-009

Scope: `MultiSigWallet.sol`, `SignatureValidator.sol`, `interfaces/IMultiSig.sol`
Layers used: semantic-guard, state-invariant, reentrancy, signature-replay (library only), DoS, input-arithmetic. Oracle, proxy: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: MultiSigWallet
Type: Governance (multisig wallet) -> ETE Lite, ACTE Yes, SITE Yes
States: per tx {pending, executed}
Key Invariants:
  - approvalCount[tx] == |{o in current owners : approved[tx][o]}|
  - a tx executes only with >= threshold approvals from current owners
  - 1 <= threshold <= owners.length
  - owner set changes only via self-call (wallet consensus)
Privileged Roles: owners; wallet itself (onlySelf)
Value Entry/Exit Points: receive (in), execute (out, arbitrary call)

Library: SignatureValidator -> Utility (ACTE Lite, SITE Lite)
```

## Invariant analysis

| Invariant | Violating function | Mechanism |
|---|---|---|
| approvalCount == approvals by current owners | removeOwner | approvals of removed owner stay in approvalCount |
| same | addOwner (re-add) | approved[tx][o] persists across removal/re-add |

## Findings

### [F-1] Approvals of removed owners still count towards the threshold
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: MultiSigWallet.sol#L109-L121 removeOwner(); #L90-L99 execute()
Root Cause: `removeOwner` clears `isOwner` but leaves `approved[txId][owner]` and `approvalCount` unchanged for every pending transaction. `execute` compares the stored `approvalCount` with `threshold`. The removed owner cannot `revoke` (onlyOwner).
Exploit:
1. 2-of-3 wallet. Owner M (later found malicious/compromised) submits tx T (drain to M) and approves it.
2. Wallet removes M; M's approval on T remains (count 1).
3. A single remaining owner approves T (by mistake or compromise) → count 2 → executes with only one current owner consenting. Also a lowered threshold after removals makes stale approvals sufficient alone.
Impact: Transactions execute without the required quorum of current owners; funds can be drained.
Fix: count approvals at execution over the current `owners` array, or keep an owner epoch and invalidate approvals on owner removal.
PoC:
```solidity
vm.prank(m); uint id = w.submit(m, 10 ether, "");
vm.prank(m); w.approve(id);
// wallet removes m via self-call (approved by a,b)
vm.prank(a); w.approve(id);
vm.prank(a); w.execute(id);   // succeeds with 1 current-owner approval
```

### [F-2] Removed-then-re-added owner keeps old approvals and cannot re-approve consistently
Severity: Low  |  Confidence: 20%
Location: MultiSigWallet.sol#L101-L107 addOwner(); #L76
Root Cause: `approved[tx][owner]` survives removal; on re-add the owner's past approvals reappear and old pending txs count them.
Fix: same as F-1 (owner epoch).

### [F-3] Lowering threshold or removing owners does not re-evaluate pending transactions
Severity: Low  |  Confidence: 15%
Location: MultiSigWallet.sol#L123-L127 changeThreshold()
Root Cause: Old transactions approved under a previous owner set become executable immediately when threshold drops. No expiry on transactions.
Fix: add transaction expiry / nonce binding (the unused `nonce` suggests this was intended).

### [F-4] `nonce` and `SignatureValidator` are unused; `isValidSignatureNow` would accept `address(0)` style misuse
Severity: Info  |  Confidence: 10%
Location: MultiSigWallet.sol#L23, #L95; SignatureValidator.sol#L9-L42
Root Cause: `nonce` is incremented but never bound to anything; the signature library is imported and never used; `splitSignature` does not normalise `v`.
Fix: remove dead code or implement signed approvals with EIP-712 + nonce.

### [F-5] `submit` accepts `to == address(0)`; unbounded owners loop
Severity: Info  |  Confidence: 10%
Location: MultiSigWallet.sol#L67-L71 submit(); #L113-L119 removeOwner()
Fix: validate target; bound owner count.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Stale approvals of removed owners counted | High |
| F-2 | Re-added owner revives approvals | Low |
| F-3 | Pending txs not re-evaluated / no expiry | Low |
| F-4 | Dead nonce / signature library | Info |
| F-5 | Zero target / unbounded loop | Info |

Reentrancy in `execute`: `executed = true` set before the call (CEI ok). PoC written for High, not executed (see run.md).
