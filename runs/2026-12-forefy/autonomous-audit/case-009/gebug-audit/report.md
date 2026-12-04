# Security audit report: MultiSigWallet + SignatureValidator (autonomous-audit case-009)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-009)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 214 total lines.
- **Raw findings produced by vuln-hunter**: 3.
- **Findings surviving skeptical-triager (Phase 6.5)**: 3.
- **Findings surviving PoC severity recalibration (Phase 8)**: 3.
- **Findings recommended for bounty submission**: 1.
- **Headline exploit attacker P/L**: +1,000,000 ETH (wallet balance)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/MultiSigWallet.sol | undeployed | 149 | n/a |
| src/SignatureValidator.sol | undeployed | 43 | n/a |
| src/interfaces/IMultiSig.sol | undeployed | 22 | n/a |

## Findings summary

Findings: 3 (Critical: 0, High: 1, Medium: 0, Low: 1, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | Approvals of removed owners stay in approvalCount, so pending transactions execute with fewer current-owner approvals than threshold | MultiSigWallet.sol | PASSING | 80 |
| 2 | Low | Approvals and thresholds are not versioned: raising threshold or changing owners does not invalidate old approvals | MultiSigWallet.sol | NOT_BUILT | 75 |
| 3 | Info | SignatureValidator helpers are unused and recoverSigner hashes with the eth_sign prefix only (no domain) | SignatureValidator.sol | NOT_BUILT | 75 |

## Detailed findings

- [HIGH_removed-owner-approvals-still-count](../finding/HIGH_removed-owner-approvals-still-count.md): approve increments a stored approvalCount; removeOwner never clears the removed owner's approvals or decrements counts, and the removed owner can no longer revoke (onlyOwner). execute only compares approvalCount with threshold. A compromised owner approves a drain before being removed; afterwards one current owner approval executes it.
- [LOW_stale-approvals-after-threshold-change](../finding/LOW_stale-approvals-after-threshold-change.md): nonce is incremented in execute but never used in approvals; pending transactions keep approvals from earlier owner sets.
- [INFO_signature-validator-unused](../finding/INFO_signature-validator-unused.md): Library imported but MultiSigWallet uses no signatures; if later used, digests carry no chain or contract binding.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (approvalCount equals approvals by current owners) breaks after any removeOwner.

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

# [HIGH] Approvals of removed owners stay in approvalCount, so pending transactions execute with fewer current-owner approvals than threshold

## Bounty Platform Submission Info

- **Target:** src/MultiSigWallet.sol
- **Target Description:** autonomous-audit/case-009 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | needs one remaining owner to approve (mistake or collusion) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/removed-owner-approvals-still-count/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000,000 ETH |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

approve increments a stored approvalCount; removeOwner never clears the removed owner's approvals or decrements counts, and the removed owner can no longer revoke (onlyOwner). execute only compares approvalCount with threshold. A compromised owner approves a drain before being removed; afterwards one current owner approval executes it.

## Detail

- **Contract:** MultiSigWallet.sol
- **Function:** removeOwner, execute
- **Line:** 90-121
- **Category:** governance.md: quorum / approval accounting
- **Citations:** src/MultiSigWallet.sol:L78, src/MultiSigWallet.sol:L93, src/MultiSigWallet.sol:L109-121

## Impact



## Step-by-Step Exploitation

1. owner A approves a malicious tx
2. A is removed
3. one remaining owner approves and executes

## Proof of Concept

PoC path: `report/POC/removed-owner-approvals-still-count/Exploit.t.sol`
Reproduce: `report/POC/removed-owner-approvals-still-count/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/removed-owner-approvals-still-count/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 743006)
Logs:
  Attacker P/L (ETH): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.60ms (436.69µs CPU time)
Ran 1 test suite in 4.81ms (1.60ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Count approvals at execute time over current owners, or clear approvals in removeOwner.

## Triager rejection reasons (anticipated)

- needs one remaining owner to approve (mistake or collusion)

## References

- Slither: none


---

# [LOW] Approvals and thresholds are not versioned: raising threshold or changing owners does not invalidate old approvals

## Bounty Platform Submission Info

- **Target:** src/MultiSigWallet.sol
- **Target Description:** autonomous-audit/case-009 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | multisig owners trusted |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

nonce is incremented in execute but never used in approvals; pending transactions keep approvals from earlier owner sets.

## Detail

- **Contract:** MultiSigWallet.sol
- **Function:** changeThreshold, approve
- **Line:** 73-80, 123-127
- **Category:** generic
- **Citations:** src/MultiSigWallet.sol:L73-80, src/MultiSigWallet.sol:L123-127

## Impact



## Step-by-Step Exploitation

1. owner set changes

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Bind approvals to an owner-set nonce.

## Triager rejection reasons (anticipated)

- multisig owners trusted

## References

- Slither: none


---

# [INFO] SignatureValidator helpers are unused and recoverSigner hashes with the eth_sign prefix only (no domain)

## Bounty Platform Submission Info

- **Target:** src/SignatureValidator.sol
- **Target Description:** autonomous-audit/case-009 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | dead code |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Library imported but MultiSigWallet uses no signatures; if later used, digests carry no chain or contract binding.

## Detail

- **Contract:** SignatureValidator.sol
- **Function:** recoverSigner
- **Line:** 9-11
- **Category:** generic
- **Citations:** src/SignatureValidator.sol:L9-11

## Impact



## Step-by-Step Exploitation

1. n/a

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix



## Triager rejection reasons (anticipated)

- dead code

## References

- Slither: none
