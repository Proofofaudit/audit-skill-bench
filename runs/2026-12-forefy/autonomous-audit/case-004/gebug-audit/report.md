# Security audit report: EscrowVault + FeeCollector (autonomous-audit case-004)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-004)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 168 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 3.
- **Findings surviving PoC severity recalibration (Phase 8)**: 3.
- **Findings recommended for bounty submission**: 1.
- **Headline exploit attacker P/L**: +994,500 ETH (attacker deposits 100,000 ETH; vault held 1,000,000 ETH of victim funds)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/EscrowVault.sol | undeployed | 76 | n/a |
| src/FeeCollector.sol | undeployed | 75 | n/a |
| src/interfaces/IVault.sol | undeployed | 17 | n/a |

## Findings summary

Findings: 3 (Critical: 1, High: 0, Medium: 0, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | withdrawTo sends ETH before zeroing deposits and has no nonReentrant, so a depositor re-enters and drains the vault | EscrowVault.sol | PASSING | 95 |
| 2 | Low | FeeCollector.collectFee is callable by anyone and inflates collectedFees for arbitrary callers | FeeCollector.sol | NOT_BUILT | 75 |
| 3 | Low | Stored recipient is never used: withdrawTo pays any address chosen by the depositor | EscrowVault.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_withdrawto-reentrancy-drain](../finding/CRITICAL_withdrawto-reentrancy-drain.md): withdrawTo reads deposits[msg.sender], sends amount - fee with to.call (L43) and only sets deposits[msg.sender] = 0 afterwards (L45). Unlike deposit and cancel it has no nonReentrant modifier. The receiver re-enters withdrawTo with the same unchanged balance and is paid again on every level until the vault is empty.
- [LOW_collectfee-unauthenticated](../finding/LOW_collectfee-unauthenticated.md): collectFee has no access control and never checks msg.value against the computed fee; any address can increase collectedFees[msg.sender] and emit FeeCollected events. The vault does not call it (it sends fees via a plain call to receive), so the bookkeeping is never accurate.
- [LOW_recipient-ignored](../finding/LOW_recipient-ignored.md): deposit records recipients[msg.sender] but withdrawTo sends to the caller-supplied to, so the escrow gives the recipient no guarantee.

## Fuzzing summary

See `fuzzing/FUZZING.md`. EOA-only conservation holds; the break needs a reentrant receiver (PoC).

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

- C4 Admin can set a fee tier to 10000 bps and take 100% of withdrawals (Low): REJECTED / n/a / NOT_BUILT. Sharp-edge rule 4: trusted role doing its intended job; bounded by BASIS_POINTS (FeeCollector.sol:L42).

## Cite verification

All file:line citations grep-verified against src/.


---

# Per-finding files (finding/)

# [CRITICAL] withdrawTo sends ETH before zeroing deposits and has no nonReentrant, so a depositor re-enters and drains the vault

## Bounty Platform Submission Info

- **Target:** src/EscrowVault.sol
- **Target Description:** autonomous-audit/case-004 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | none material; standard CEI violation |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/withdrawto-reentrancy-drain/Exploit.t.sol |
| `measured_attacker_pl_usd` | +994,500 ETH |
| `measured_victim_loss_usd` | 994,500 ETH of victim deposits |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

withdrawTo reads deposits[msg.sender], sends amount - fee with to.call (L43) and only sets deposits[msg.sender] = 0 afterwards (L45). Unlike deposit and cancel it has no nonReentrant modifier. The receiver re-enters withdrawTo with the same unchanged balance and is paid again on every level until the vault is empty.

## Detail

- **Contract:** EscrowVault.sol
- **Function:** withdrawTo
- **Line:** 39-51
- **Category:** generic: reentrancy
- **Citations:** src/EscrowVault.sol:L39-51, src/EscrowVault.sol:L43, src/EscrowVault.sol:L45

## Impact



## Step-by-Step Exploitation

1. attacker contract deposits X
2. calls withdrawTo(self)
3. receive() re-enters withdrawTo while vault balance >= X
4. each level pays X - fee from other users' deposits

## Proof of Concept

PoC path: `report/POC/withdrawto-reentrancy-drain/Exploit.t.sol`
Reproduce: `report/POC/withdrawto-reentrancy-drain/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/withdrawto-reentrancy-drain/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 581632)
Logs:
  Net attacker P/L (ETH): 994500
  Vault balance before/after (ETH): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.42ms (607.64µs CPU time)
Ran 1 test suite in 4.48ms (1.42ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add nonReentrant and set deposits[msg.sender] = 0 before the external call.

## Triager rejection reasons (anticipated)

- none material; standard CEI violation

## References

- Slither: reentrancy-eth (withdrawTo)


---

# [LOW] FeeCollector.collectFee is callable by anyone and inflates collectedFees for arbitrary callers

## Bounty Platform Submission Info

- **Target:** src/FeeCollector.sol
- **Target Description:** autonomous-audit/case-004 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | no on-chain consumer of collectedFees (off-chain-only ceiling rule G) |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

collectFee has no access control and never checks msg.value against the computed fee; any address can increase collectedFees[msg.sender] and emit FeeCollected events. The vault does not call it (it sends fees via a plain call to receive), so the bookkeeping is never accurate.

## Detail

- **Contract:** FeeCollector.sol
- **Function:** collectFee
- **Line:** 54-59
- **Category:** generic
- **Citations:** src/FeeCollector.sol:L54-59

## Impact



## Step-by-Step Exploitation

1. call collectFee(any, huge)

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Restrict to the vault and require msg.value == fee, or remove.

## Triager rejection reasons (anticipated)

- no on-chain consumer of collectedFees (off-chain-only ceiling rule G)

## References

- Slither: none


---

# [LOW] Stored recipient is never used: withdrawTo pays any address chosen by the depositor

## Bounty Platform Submission Info

- **Target:** src/EscrowVault.sol
- **Target Description:** autonomous-audit/case-004 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | depositor withdrawing own funds may be intended |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

deposit records recipients[msg.sender] but withdrawTo sends to the caller-supplied to, so the escrow gives the recipient no guarantee.

## Detail

- **Contract:** EscrowVault.sol
- **Function:** withdrawTo, updateRecipient
- **Line:** 35, 39-51, 62-67
- **Category:** generic
- **Citations:** src/EscrowVault.sol:L35, src/EscrowVault.sol:L39-51, src/EscrowVault.sol:L62-67

## Impact



## Step-by-Step Exploitation

1. depositor calls withdrawTo(self)

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Pay recipients[msg.sender] or drop the field.

## Triager rejection reasons (anticipated)

- depositor withdrawing own funds may be intended

## References

- Slither: none
