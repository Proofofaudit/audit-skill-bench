# ZeroSkills report: logic-and-arithmetics case-011

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/VestingVault.sol`, `src/GrantScheduler.sol`, `src/interfaces/IVesting.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Grant` struct mapping; `vested` copies `grants[b]` into memory; `ScheduledGrant[]` array. |
| symmetry-sniper | PASS | Pairs: `createGrant`/`revokeGrant`, `claim`/`vested`, `scheduleGrant`/`markExecuted`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth phase 2

`vested` copies the grant to memory (`Grant memory g`) but is `view` and never mutates it, so the skill's "do not report" rule applies. `claim`, `revokeGrant` and `accelerate` all write through `Grant storage g`. No lost writes.

## Symmetry checks with no finding

- `claim` after `revokeGrant`: `revokedVested >= claimed` holds because `claimed <= vested` at revocation, so `vested - claimed` cannot underflow.
- `accelerate` only shortens duration, so `vested` is monotonic and `claimable` cannot underflow.

## Findings

### [L-1] `accelerate` can set `duration <= cliff`, breaking the invariant enforced in `createGrant`

- File: `VestingVault.sol`, lines 99-106, function `accelerate`
- `createGrant` requires `duration > cliff`; `accelerate` only requires `newDuration < g.duration`. With `newDuration <= cliff` the schedule becomes a single cliff release of 100 %. No value is lost but the vesting shape differs from what the parameters advertise.

### [L-2] A beneficiary can only ever have one grant

- File: `VestingVault.sol`, lines 51-63, function `createGrant`
- `grants[beneficiary].total != 0` blocks a new grant even after full claim or revocation. A second grant needs a new address.

### [L-3] `GrantScheduler.markExecuted` is not linked to `VestingVault`

- File: `GrantScheduler.sol`, lines 33-49
- Marking a scheduled grant executed creates nothing in the vault, and the scheduled `cliff`/`duration` start from the vault's `createGrant` time, not from scheduling. The scheduler's state can disagree with the vault.

### [L-4] `transferAdmin` accepts `address(0)` in both contracts

- Files: `GrantScheduler.sol` lines 67-69; `VestingVault.sol` lines 127-130
- A mistaken transfer permanently disables grant creation, revocation and acceleration; tokens returned on revocation would go to `address(0)`.
