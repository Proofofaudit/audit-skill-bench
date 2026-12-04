# ZeroSkills report: case-05 (CTFVoting, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | struct array `proposals` writes, `hasVoted` mapping, `owner` and `votingDeadline` writes |
| symmetry-sniper | Fail | No mirrored pair (addProposal has no remove; vote has no unvote) |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Storage inventory (slot-sleuth step 1)

| Variable | Writers | Guard |
|---|---|---|
| `proposals` | constructor, `addProposal`, `vote` (`voteCount++`) | addProposal: onlyOwner |
| `hasVoted` | `vote` | per msg.sender |
| `owner` | constructor, `setOwner` | **none** |
| `votingDeadline` | constructor, `extendVoting` | onlyOwner |

Step 2: `vote` increments `proposals[i].voteCount` directly in storage; `getProposal` copies to memory but is `view` (not reported per the skill). No lost writes.

## Findings

### [H-01] Anyone can overwrite `owner` through setOwner and take over the vote
- Detector / probe: slot-sleuth step 1 inventory and step 3 (untrusted write to the owner/admin variable, listed as a realistic overwrite target); step 5 impact class: privilege escalation
- Location: `setOwner`, lines 45-47
- `setOwner` has no access control, so any caller can set `owner` to themselves. The new owner can then call `extendVoting` without limit (including after the deadline, which reopens voting because `extendVoting` has no deadline check) and `addProposal`.
- Impact: governance takeover. An attacker can keep voting open until a preferred outcome wins, or add proposals at will.
- Fix: add `onlyOwner` to `setOwner` and reject `address(0)`.

## Summary

1 finding (1 High).
