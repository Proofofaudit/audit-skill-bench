# Security audit report: ConditionalEscrow + EscrowFactory (autonomous-audit case-002)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-002)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 200 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: recipient loses the full escrow (1,000,000 ETH in PoC)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/ConditionalEscrow.sol | undeployed | 104 | n/a |
| src/EscrowFactory.sol | undeployed | 79 | n/a |
| src/interfaces/IEscrow.sol | undeployed | 17 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 2, Medium: 0, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | ConditionalEscrow.refund has no time or dispute check: depositor can claw back funds after releaseBlock or while a dispute is open | ConditionalEscrow.sol | PASSING | 85 |
| 2 | High | release ignores the disputed flag, so anyone can settle a disputed escrow to the recipient after releaseBlock | ConditionalEscrow.sol | PASSING | 80 |
| 3 | Low | Payouts use transfer (2300 gas); a contract recipient/depositor with a non-trivial receive cannot be paid | ConditionalEscrow.sol | NOT_BUILT | 75 |
| 4 | Low | Arbitrator can be set to address(0) in constructor/setArbitrator, permanently disabling dispute resolution | ConditionalEscrow.sol | NOT_BUILT | 75 |

## Detailed findings

- [HIGH_refund-ignores-release-and-dispute](../finding/HIGH_refund-ignores-release-and-dispute.md): refund only checks msg.sender == depositor and !settled. Unlike ConditionalEscrowMinimal.refundToDepositor (EscrowFactory.sol:L75), it does not require block.number < releaseBlock and ignores e.disputed. A depositor can receive the goods/service, then refund after the release block or front-run the arbitrator's resolveDispute, so the recipient is never paid and the arbitration is void.
- [HIGH_release-bypasses-dispute](../finding/HIGH_release-bypasses-dispute.md): raiseDispute sets e.disputed but release never checks it. Once releaseBlock is reached anyone can call release and pay the recipient, overriding the depositor's dispute before the arbitrator rules.
- [LOW_transfer-2300-gas-stuck](../finding/LOW_transfer-2300-gas-stuck.md): address.transfer forwards 2300 gas; smart-wallet recipients revert, blocking release (and ConditionalEscrowMinimal.release at EscrowFactory.sol:L69).
- [LOW_arbitrator-zero-address](../finding/LOW_arbitrator-zero-address.md): No zero-address check; with arbitrator = 0 disputed escrows can never be resolved via resolveDispute.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 single payout holds; the bugs are missing preconditions, shown by PoCs.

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

# [HIGH] ConditionalEscrow.refund has no time or dispute check: depositor can claw back funds after releaseBlock or while a dispute is open

## Bounty Platform Submission Info

- **Target:** src/ConditionalEscrow.sol
- **Target Description:** autonomous-audit/case-002 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | depositor is a party; requires depositor to act in bad faith |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/refund-ignores-release-and-dispute/Exploit.t.sol |
| `measured_attacker_pl_usd` | depositor keeps escrow |
| `measured_victim_loss_usd` | 1,000,000 ETH (recipient) |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

refund only checks msg.sender == depositor and !settled. Unlike ConditionalEscrowMinimal.refundToDepositor (EscrowFactory.sol:L75), it does not require block.number < releaseBlock and ignores e.disputed. A depositor can receive the goods/service, then refund after the release block or front-run the arbitrator's resolveDispute, so the recipient is never paid and the arbitration is void.

## Detail

- **Contract:** ConditionalEscrow.sol
- **Function:** refund
- **Line:** 63-70
- **Category:** generic: state-machine logic error
- **Citations:** src/ConditionalEscrow.sol:L63-70, src/ConditionalEscrow.sol:L57

## Impact



## Step-by-Step Exploitation

1. create escrow for recipient
2. after releaseBlock (or after recipient raises a dispute) depositor calls refund(id)
3. resolveDispute/release now revert AlreadySettled

## Proof of Concept

PoC path: `report/POC/refund-ignores-release-and-dispute/Exploit.t.sol`
Reproduce: `report/POC/refund-ignores-release-and-dispute/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/refund-ignores-release-and-dispute/Exploit.t.sol:Exploit_refund
[PASS] testExploit_VictimLoss() (gas: 285772)
Logs:
  Victim (recipient) loss: 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.29ms (272.28µs CPU time)
Ran 1 test suite in 4.81ms (1.29ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(block.number < e.releaseBlock && !e.disputed) in refund.

## Triager rejection reasons (anticipated)

- depositor is a party; requires depositor to act in bad faith

## References

- Slither: none


---

# [HIGH] release ignores the disputed flag, so anyone can settle a disputed escrow to the recipient after releaseBlock

## Bounty Platform Submission Info

- **Target:** src/ConditionalEscrow.sol
- **Target Description:** autonomous-audit/case-002 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | dispute must remain open until releaseBlock |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/release-bypasses-dispute/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | 1,000,000 ETH (depositor) |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

raiseDispute sets e.disputed but release never checks it. Once releaseBlock is reached anyone can call release and pay the recipient, overriding the depositor's dispute before the arbitrator rules.

## Detail

- **Contract:** ConditionalEscrow.sol
- **Function:** release
- **Line:** 54-61
- **Category:** generic: state-machine logic error
- **Citations:** src/ConditionalEscrow.sol:L54-61, src/ConditionalEscrow.sol:L76

## Impact



## Step-by-Step Exploitation

1. depositor raises dispute
2. after releaseBlock recipient calls release(id)
3. arbitrator resolveDispute reverts AlreadySettled

## Proof of Concept

PoC path: `report/POC/release-bypasses-dispute/Exploit.t.sol`
Reproduce: `report/POC/release-bypasses-dispute/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/release-bypasses-dispute/Exploit.t.sol:Exploit_release
[PASS] testExploit_VictimLoss() (gas: 284863)
Logs:
  Victim (depositor) loss: 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.11ms (259.99µs CPU time)
Ran 1 test suite in 4.32ms (1.11ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

if (e.disputed) revert in release.

## Triager rejection reasons (anticipated)

- dispute must remain open until releaseBlock

## References

- Slither: none


---

# [LOW] Payouts use transfer (2300 gas); a contract recipient/depositor with a non-trivial receive cannot be paid

## Bounty Platform Submission Info

- **Target:** src/ConditionalEscrow.sol
- **Target Description:** autonomous-audit/case-002 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | depositor may still refund; self-selected party |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

address.transfer forwards 2300 gas; smart-wallet recipients revert, blocking release (and ConditionalEscrowMinimal.release at EscrowFactory.sol:L69).

## Detail

- **Contract:** ConditionalEscrow.sol
- **Function:** release, refund, resolveDispute
- **Line:** 59, 68, 86, 88
- **Category:** generic
- **Citations:** src/ConditionalEscrow.sol:L59, src/ConditionalEscrow.sol:L68, src/ConditionalEscrow.sol:L86, src/ConditionalEscrow.sol:L88

## Impact



## Step-by-Step Exploitation

1. recipient is a multisig with receive logic
2. release reverts

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use call{value:} with checks-effects-interactions.

## Triager rejection reasons (anticipated)

- depositor may still refund; self-selected party

## References

- Slither: arbitrary-send-eth


---

# [LOW] Arbitrator can be set to address(0) in constructor/setArbitrator, permanently disabling dispute resolution

## Bounty Platform Submission Info

- **Target:** src/ConditionalEscrow.sol
- **Target Description:** autonomous-audit/case-002 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin misconfiguration only |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

No zero-address check; with arbitrator = 0 disputed escrows can never be resolved via resolveDispute.

## Detail

- **Contract:** ConditionalEscrow.sol
- **Function:** constructor, setArbitrator
- **Line:** 37-44
- **Category:** generic
- **Citations:** src/ConditionalEscrow.sol:L37-44

## Impact



## Step-by-Step Exploitation

1. deploy with 0 or setArbitrator(0)

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Reject address(0).

## Triager rejection reasons (anticipated)

- admin misconfiguration only

## References

- Slither: none
