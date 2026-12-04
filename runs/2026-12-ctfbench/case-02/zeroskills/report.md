# ZeroSkills report: case-02 (Vesting, src/Contract.sol)

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7. Each of the five detectors was applied with its own applicability gates and probes.

## Applicability gates

| Detector | Gate | Reason |
|---|---|---|
| slot-sleuth | Pass | `balances` / `releaseTime` mapping writes; inline assembly present (reads calldata, not storage) |
| symmetry-sniper | Pass | deposit / release pair; `processReleaseForMyself` wrapper vs core `processRelease` |
| test-terminator | Fail | No tests in the case |
| univ4-hook-harbinger | Fail | No v4 hook |
| vyper-vanguard | Fail | Solidity only |

## Storage inventory (slot-sleuth step 1)

`balances` (deposit +, processRelease -), `releaseTime` (set once on first deposit). The assembly block only reads calldata, so slot-sleuth steps 3-4 find no slot-write issue.

## Findings

### [H-01] processRelease sends ETH to a truncated address, so released funds are lost
- Detector / probe: symmetry-sniper probe 2 (deposit/release pair does not return value to the depositor's chosen recipient)
- Location: `processRelease`, lines 29-31 and 38
- The second ABI argument is a 32-byte word at calldata offset 36 with the address in its low 20 bytes. `shr(96, calldataload(36))` shifts the word right by 12 bytes, which yields the top 8 bytes of the address preceded by zeros. The caller's balance is debited and the ETH goes to `0x000000000000000000000000<first 8 bytes of recipient>`, an address nobody controls.
- Impact: every release through `processRelease` permanently loses the released ETH.
- Fix: use the declared parameter (`address _recipient`) instead of assembly; if assembly is kept, use `calldataload(36)` masked to 160 bits.

### [H-02] processReleaseForMyself always reverts, so the wrapper cannot release funds
- Detector / probe: symmetry-sniper probe 1/2 (wrapper vs the core function it calls)
- Location: `processReleaseForMyself` line 24, `processRelease` lines 29-33
- `processRelease` is called internally, so `calldataload(36)` reads the outer calldata of `processReleaseForMyself(uint256)`, which is only 36 bytes long. Reading past the end returns zero, `_recipient` is `address(0)`, and the `Invalid recipient` check reverts.
- Impact: the "release to myself" path is permanently unusable. With H-01, users have no working way to get their deposit back, so deposited ETH is effectively locked or lost.
- Fix: pass `msg.sender` through as a real parameter and stop reading calldata directly.

## Summary

2 findings (2 High), one root cause (line 30).
