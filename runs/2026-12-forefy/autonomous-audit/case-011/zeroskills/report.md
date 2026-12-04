# ZeroSkills report: autonomous-audit case-011

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/VestedAirdrop.sol`, `src/MerkleLib.sol`, `src/interfaces/IAirdrop.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Window` struct writes, nested per-window claim mappings. |
| symmetry-sniper | PASS | Pairs: `addWindow`/`revokeWindow`, `claim`/`claimable`, `claim`/`accelerateVesting` (same proof check), `leafHash`/`doubleLeafHash`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [M-1] Claims are not bounded by the window's `totalAllocation`, so one window can spend another's tokens and `revokeWindow` can be bricked (slot-sleuth phase 5 / symmetry-sniper add-revoke diff)

- File: `VestedAirdrop.sol`, lines 90-128, functions `claim`, `revokeWindow`
- `claim` increases `w.claimed` without checking `w.claimed <= w.totalAllocation`. The per-user allocation comes from the Merkle leaf, and nothing ties the sum of leaves (plus the 5 % acceleration bonus) to `totalAllocation`. All windows draw from one token balance.
- Sequence: a window whose leaves sum above `totalAllocation` (a mis-built tree, or bonuses from `accelerateVesting`) lets its claimants take tokens funded for other windows. Once `w.claimed > w.totalAllocation`, `revokeWindow` underflows at line 123 and always reverts.
- Impact: cross-window insolvency (later claimants of other windows cannot claim) and an admin who cannot revoke.
- Fix: `require(w.claimed + amount <= w.totalAllocation)` in `claim`, and fund the bonus explicitly.

### [M-2] `revokeWindow` sweeps vested but unclaimed tokens (symmetry-sniper, pair diff)

- File: `VestedAirdrop.sol`, lines 119-128, function `revokeWindow`
- Revocation sends `totalAllocation - claimed` to the admin and sets `revoked`, after which `claim` reverts and `claimable` returns 0. Tokens already vested to users (even after `endTime`, when 100 % is vested) are taken.
- Impact: users lose vested entitlements; revocation is not limited to the unvested part.
- Fix: keep vested-but-unclaimed amounts claimable after revocation, sweep only the unvested remainder.

### [M-3] Merkle leaf is not bound to the window id (symmetry-sniper, pair diff `leafHash`/`doubleLeafHash`)

- Files: `VestedAirdrop.sol` lines 94 and 113; `MerkleLib.sol` lines 33-39
- `claim` and `accelerateVesting` use `leafHash(account, amount)`; the library's `doubleLeafHash(account, windowId, amount)` exists but is unused. If the admin reuses a recipient list (and thus root) across windows, or two windows share leaves, a proof for one window is valid for the other, and each window pays the full allocation.
- Fix: use `doubleLeafHash` with the window id.

### [L-1] `token.transfer` return values are ignored

- File: `VestedAirdrop.sol`, lines 100 and 125
- For tokens that return `false`, a failed claim still marks the amount as claimed and the user loses it.

### [L-2] Claims on an unconfigured window revert with division by zero

- File: `VestedAirdrop.sol`, lines 75-81, function `claimable`
- For an id `>= windowCount`, `duration` is 0 and `claimable` panics. No funds at risk.
