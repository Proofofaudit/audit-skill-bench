# Security audit report: VestedAirdrop + MerkleLib (autonomous-audit case-011)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-011)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 184 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/VestedAirdrop.sol | undeployed | 129 | n/a |
| src/MerkleLib.sol | undeployed | 40 | n/a |
| src/interfaces/IAirdrop.sol | undeployed | 15 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 2, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | claim never checks w.claimed against w.totalAllocation: one window can consume tokens of other windows and then revokeWindow underflows | VestedAirdrop.sol | PASSING | 65 |
| 2 | Medium | revokeWindow sends all unclaimed tokens, including already-vested amounts, to the admin | VestedAirdrop.sol | PASSING | 60 |
| 3 | Low | Leaf hash omits windowId (doubleLeafHash is unused), so one proof works in every window that reuses a root | MerkleLib.sol | NOT_BUILT | 75 |
| 4 | Low | token.transfer return values ignored in claim and revokeWindow | VestedAirdrop.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_window-claims-exceed-allocation](../finding/MEDIUM_window-claims-exceed-allocation.md): Windows share one token balance. claim adds to w.claimed without requiring w.claimed <= w.totalAllocation, so a Merkle tree whose leaves sum above the declared allocation lets its claimers take other windows' tokens. Afterwards totalAllocation - claimed underflows and revokeWindow reverts.
- [MEDIUM_revoke-confiscates-vested](../finding/MEDIUM_revoke-confiscates-vested.md): After revoke, claim reverts (WindowRevoked) and claimable returns 0, so users lose tokens that had fully vested. The admin receives totalAllocation - claimed.
- [LOW_leaf-not-bound-to-window](../finding/LOW_leaf-not-bound-to-window.md): VestedAirdrop uses leafHash(account, amount); if the admin reuses a root or tree across windows, users claim in each.
- [LOW_unchecked-transfer](../finding/LOW_unchecked-transfer.md): With a falsy token a failed transfer still records the claim, losing the user's allocation.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Per-user vesting stays within allocation; the cross-window cap break is shown by PoC.

## Methodology

- Static analysis: Slither 23 targeted detectors + human-summary (Aderyn not installed).
- Manual: vuln-hunter pass per subsystem (inline, no subagent tool), skeptical-triager pass on MEDIUM+.
- Fuzzing: Foundry fuzz / invariant tests (Echidna, Medusa not installed).
- PoC: Foundry deploy-from-source tests (contracts are undeployed; no fork).

## Surfaces worth re-auditing later

None.

## Out of scope

No bounty page; see definition/BOUNTY_MATRIX.md.

## Honest negative notes (if applicable)

None.

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [MEDIUM] claim never checks w.claimed against w.totalAllocation: one window can consume tokens of other windows and then revokeWindow underflows

## Bounty Platform Submission Info

- **Target:** src/VestedAirdrop.sol
- **Target Description:** autonomous-audit/case-011 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 65 |
| `single_strongest_reject` | requires an admin-built tree that exceeds the declared allocation |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/window-claims-exceed-allocation/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 400,000 tokens of window 1 in PoC |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Windows share one token balance. claim adds to w.claimed without requiring w.claimed <= w.totalAllocation, so a Merkle tree whose leaves sum above the declared allocation lets its claimers take other windows' tokens. Afterwards totalAllocation - claimed underflows and revokeWindow reverts.

## Detail

- **Contract:** VestedAirdrop.sol
- **Function:** claim, revokeWindow
- **Line:** 90-128
- **Category:** generic: accounting cap
- **Citations:** src/VestedAirdrop.sol:L96-100, src/VestedAirdrop.sol:L123

## Impact



## Step-by-Step Exploitation

1. window 0 tree sums above its allocation
2. claimers of window 0 claim
3. window 1 claims fail; revokeWindow(0) reverts

## Proof of Concept

PoC path: `report/POC/window-claims-exceed-allocation/Exploit.t.sol`
Reproduce: `report/POC/window-claims-exceed-allocation/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/window-claims-exceed-allocation/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 656767)
Logs:
  Window 0 claimed vs allocation 100k: 500000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.11ms (334.40µs CPU time)
Ran 1 test suite in 4.66ms (1.11ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(w.claimed + amount <= w.totalAllocation).

## Triager rejection reasons (anticipated)

- requires an admin-built tree that exceeds the declared allocation

## References

- Slither: none


---

# [MEDIUM] revokeWindow sends all unclaimed tokens, including already-vested amounts, to the admin

## Bounty Platform Submission Info

- **Target:** src/VestedAirdrop.sol
- **Target Description:** autonomous-audit/case-011 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 60 |
| `single_strongest_reject` | admin is trusted; revocation may be the intended policy |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/revoke-confiscates-vested/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 1,000,000 vested tokens |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 25% |

## Summary

After revoke, claim reverts (WindowRevoked) and claimable returns 0, so users lose tokens that had fully vested. The admin receives totalAllocation - claimed.

## Detail

- **Contract:** VestedAirdrop.sol
- **Function:** revokeWindow
- **Line:** 119-128
- **Category:** generic: privileged confiscation
- **Citations:** src/VestedAirdrop.sol:L122-126, src/VestedAirdrop.sol:L92

## Impact



## Step-by-Step Exploitation

1. users have vested but unclaimed tokens
2. admin revokes

## Proof of Concept

PoC path: `report/POC/revoke-confiscates-vested/Exploit.t.sol`
Reproduce: `report/POC/revoke-confiscates-vested/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/revoke-confiscates-vested/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLoss() (gas: 382478)
Logs:
  Victim vested loss (tokens): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.38ms (342.81µs CPU time)
Ran 1 test suite in 6.74ms (1.38ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Pay or reserve vested amounts at revoke time; only reclaim unvested.

## Triager rejection reasons (anticipated)

- admin is trusted; revocation may be the intended policy

## References

- Slither: none


---

# [LOW] Leaf hash omits windowId (doubleLeafHash is unused), so one proof works in every window that reuses a root

## Bounty Platform Submission Info

- **Target:** src/MerkleLib.sol
- **Target Description:** autonomous-audit/case-011 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin controls roots |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

VestedAirdrop uses leafHash(account, amount); if the admin reuses a root or tree across windows, users claim in each.

## Detail

- **Contract:** MerkleLib.sol
- **Function:** leafHash
- **Line:** 33-39
- **Category:** generic
- **Citations:** src/MerkleLib.sol:L33-35, src/MerkleLib.sol:L37-39

## Impact



## Step-by-Step Exploitation

1. root reuse

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use doubleLeafHash with windowId.

## Triager rejection reasons (anticipated)

- admin controls roots

## References

- Slither: none


---

# [LOW] token.transfer return values ignored in claim and revokeWindow

## Bounty Platform Submission Info

- **Target:** src/VestedAirdrop.sol
- **Target Description:** autonomous-audit/case-011 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | token dependent |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

With a falsy token a failed transfer still records the claim, losing the user's allocation.

## Detail

- **Contract:** VestedAirdrop.sol
- **Function:** claim, revokeWindow
- **Line:** 100, 125
- **Category:** generic
- **Citations:** src/VestedAirdrop.sol:L100, src/VestedAirdrop.sol:L125

## Impact



## Step-by-Step Exploitation

1. falsy token

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use SafeERC20.

## Triager rejection reasons (anticipated)

- token dependent

## References

- Slither: unchecked-transfer
