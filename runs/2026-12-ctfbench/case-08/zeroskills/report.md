# ZeroSkills report: case-08 (Vesting, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `released` accounting total updated in `release` |
| symmetry-sniper | Fail | No mirrored pair (release only; no deposit/revoke counterpart in the contract) |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Slot-sleuth

- Step 1 inventory: constructor sets `token`, `beneficiary`, `start`, `cliff`, `duration`; `release` writes `released += unreleased`.
- Step 2 (lost writes): `released` is written directly to storage before the transfer. None found.
- Step 3 (attacker-influenced slots): no computed keys. Not applicable.
- Step 4 (upgrade layout): no proxy. Not applicable.
- Step 5 (other storage semantics): `vestedAmount` derives the total from `balanceOf(this) + released`, which stays consistent with `released` after each release. None found.

## Findings

None. The skill's gates and probes did not produce a finding with a clear persistence or state-integrity impact, and the skill says not to force findings.
