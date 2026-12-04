# ZeroSkills report: logic-and-arithmetics case-018

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/VestingFactory.sol`, `src/interfaces/IVestingFactory.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Schedule` struct mapping, `beneficiarySchedules` arrays. |
| symmetry-sniper | PASS | Pairs: `createSchedule`/`createScheduleForToken` (two variants), `claim`/`terminate`, `claimable`/`totalClaimable`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

All writes go through `Schedule storage s`; `claim` updates `claimed` before the transfer. No lost writes, assembly or proxy.

## Findings

### [M-1] `createSchedule` (the interface entry point) creates unfunded schedules whose claims pay nothing (symmetry-sniper, variant diff)

- File: `VestingFactory.sol`, lines 54-62 and 119-130, functions `createSchedule`, `claim`
- `createSchedule` passes `token = address(0)`. `_createSchedule` then pulls no tokens, and `claim` skips the transfer for `token == address(0)` but still marks the amount as `claimed` and emits `Claimed`.
- Impact: schedules created through the `IVestingFactory` interface look valid on-chain and in events, but the beneficiary never receives anything; `claimed` reaches `total` with no payout.
- Fix: remove the token-less variant or require a token.

### [L-1] `totalClaimable` excludes terminated schedules that still have a claimable vested balance

- File: `VestingFactory.sol`, lines 150-157, function `totalClaimable`
- After `terminate`, `terminatedVested - claimed` remains claimable through `claim`, but `totalClaimable` skips terminated schedules, under-reporting what the beneficiary is owed.

### [L-2] `start` is not validated

- File: `VestingFactory.sol`, lines 75-103, function `_createSchedule`
- A `start` in the past makes the schedule partly or fully vested at creation; a very distant `start` locks tokens indefinitely. No bounds against `block.timestamp`.

### [L-3] `transferAdmin` accepts `address(0)`

- File: `VestingFactory.sol`, lines 159-162
- Transferring to the zero address disables schedule creation and termination permanently.
