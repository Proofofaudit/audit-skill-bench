# QuillShield BSA Audit — autonomous-audit case-011

Scope: `VestedAirdrop.sol`, `MerkleLib.sol`, `interfaces/IAirdrop.sol`
Layers used: state-invariant (primary), semantic-guard, signature-replay (Merkle proof binding), input-arithmetic, external-call. Oracle, proxy, reentrancy (no callbacks on plain ERC20), DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: VestedAirdrop
Type: Token distribution (multi-window linear vesting airdrop) -> ETE Yes, ACTE Yes, SITE Yes
States: per window {pending, vesting, ended, revoked}
Key Invariants:
  - w.claimed <= w.totalAllocation
  - Σ_windows (totalAllocation - claimed) <= token.balanceOf(this)
  - windowClaimed[w][u] <= leaf allocation of u in w
  - a vested amount belongs to the user
Privileged Roles: admin (windows, acceleration, revoke)
Value Entry/Exit Points: claim (out), revokeWindow (out to admin); funding is an off-contract transfer

Library: MerkleLib -> Utility (ACTE Lite, SITE Lite)
```

## Invariant analysis

| Invariant | Function | Status |
|---|---|---|
| w.claimed <= w.totalAllocation | claim | not enforced |
| per-window funds segregated | claim, revokeWindow | shared pool, not enforced |
| Σ outstanding <= balance | addWindow | no funding check |

## Findings

### [F-1] Window allocation is never enforced; claims of one window can consume tokens backing other windows
Severity: High  |  Confidence: 49% (E=0.7, F=0.7, I=4, FP=0.4)
Location: VestedAirdrop.sol#L90-L102 claim(), #L62-L73 addWindow()
Root Cause: `claim` checks only the Merkle leaf; there is no `w.claimed + amount <= w.totalAllocation`. All windows share one token balance and `addWindow` does not pull or verify funding. If a tree's leaf sum exceeds its `totalAllocation` (admin error or malicious tree), its claimers drain tokens that back other windows.
Exploit: 1. Window 0 (1000 tokens, funded), window 1 with tree summing 2000 but `totalAllocation = 1000`. 2. Window-1 claimers take 2000. 3. Window-0 users' claims revert for insufficient balance, and `revokeWindow(1)` reverts on `totalAllocation - claimed` underflow.
Impact: Users of other windows lose their airdrop; revoke for the over-claimed window is bricked.
Fix: `require(w.claimed + amount <= w.totalAllocation)`; pull `totalAllocation` in `addWindow`.
PoC:
```solidity
uint id1 = ad.addWindow(rootSum2000, t0, t1, 1000e18);
vm.warp(t1); vm.prank(u); ad.claim(id1, 2000e18, proof);   // succeeds, takes other window's funds
vm.expectRevert(); ad.revokeWindow(id1);
```

### [F-2] `revokeWindow` confiscates already-vested, unclaimed tokens and pays them to the admin
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: VestedAirdrop.sol#L119-L128, revokeWindow(); #L77 claimable()
Root Cause: After revocation `claimable` returns 0 and `claim` reverts, even for amounts already vested (including fully vested windows after `endTime`). `unclaimed = totalAllocation - claimed` is sent to the admin.
Exploit: admin (or compromised key) revokes a window just before `endTime`; all vested balances move to admin.
Impact: Users lose vested airdrop; total admin control over entitlements.
Fix: snapshot vested amounts at revocation and keep them claimable; only return unvested tokens.

### [F-3] Merkle leaf does not include `windowId` or contract address: proofs are valid across windows sharing a root and across deployments
Severity: Low  |  Confidence: 20%
Location: VestedAirdrop.sol#L94, #L113; MerkleLib.sol#L33-L39
Root Cause: `leafHash(account, amount)` is used; the existing `doubleLeafHash(account, windowId, amount)` is unused. Reusing a tree for a second window (or another airdrop contract) grants the full allocation again.
Fix: use `doubleLeafHash` (and preferably double-hash leaves, OZ style).

### [F-4] `revokeWindow` works on non-existent windows
Severity: Low  |  Confidence: 15%
Location: VestedAirdrop.sol#L119-L128
Root Cause: For `windowId >= windowCount`, `totalAllocation = 0` so it emits `Revoked` and marks the id revoked; a later `addWindow` overwrites it, so harmless besides events, but `claim` on a never-created id with an empty proof against `merkleRoot = 0` only fails because leaf != 0.
Fix: `require(windowId < windowCount)`.

### [F-5] Unchecked ERC20 `transfer` return values
Severity: Low  |  Confidence: 15%
Location: VestedAirdrop.sol#L100, #L125
Root Cause: false-returning tokens mark claims as done while no tokens move.
Fix: SafeERC20.

### [F-6] `addWindow` accepts past `startTime` and zero root
Severity: Info  |  Confidence: 10%
Location: VestedAirdrop.sol#L62-L73
Fix: validate `startTime >= block.timestamp`, `merkleRoot != 0`.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Window allocation not enforced, cross-window drain | High |
| F-2 | Revoke confiscates vested tokens | Medium |
| F-3 | Leaf lacks windowId/contract | Low |
| F-4 | Revoke unknown window | Low |
| F-5 | Unchecked transfer | Low |
| F-6 | Window parameter validation | Info |

PoC written for High, not executed (see run.md).
