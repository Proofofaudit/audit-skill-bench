# ZeroSkills report: case-03 (Airdrop, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `participants` array push, `registered` mapping, `distributed` flag |
| symmetry-sniper | Fail | No mirrored pair (register has no inverse; distribute has no single-item variant) |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Slot-sleuth

- Step 1 inventory: `registered[msg.sender] = true` and `participants.push` in `register`; `distributed = true` in `distribute`. Immutables set in constructor.
- Step 2 (lost writes): all writes go directly to storage. None found.
- Step 3 (attacker-influenced slots): keys are `msg.sender` only. None found.
- Step 4 (upgrade layout): no proxy or upgrade path. Not applicable.
- Step 5 (other storage semantics): `registered` and `participants` stay consistent; nothing is deleted. None found.

## Findings

None. The skill's gates and probes did not produce a finding with a clear persistence or state-integrity impact, and the skill says not to force findings.
