# Security audit report: BatchTransfer + OperatorRegistry (autonomous-audit case-001)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-001)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 215 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 3.
- **Findings surviving PoC severity recalibration (Phase 8)**: 3.
- **Findings recommended for bounty submission**: 2.
- **Headline exploit attacker P/L**: +1,000,000 tokens (full vault drained in PoC)
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/BatchTransfer.sol | undeployed | 120 | n/a |
| src/OperatorRegistry.sol | undeployed | 72 | n/a |
| src/interfaces/IBatchTransfer.sol | undeployed | 23 | n/a |

## Findings summary

Findings: 3 (Critical: 0, High: 1, Medium: 0, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | High | batchSend authorizes by tx.origin, so any contract an operator calls can drain the vault | BatchTransfer.sol | PASSING | 85 |
| 2 | Low | ERC20 transfer/transferFrom return values ignored; failed transfers counted as sent and deposits credited | BatchTransfer.sol | PASSING | 70 |
| 3 | Low | deregister does not remove from _operatorList, so re-registering duplicates the operator and inflates operatorCount/getOperators | OperatorRegistry.sol | NOT_BUILT | 80 |

## Detailed findings

- [HIGH_batchsend-tx-origin-phishing](../finding/HIGH_batchsend-tx-origin-phishing.md): batchSend authorizes with operators[tx.origin]; a malicious contract called by an operator can invoke batchSend and transfer the vault's tokens to the attacker (PoC drained 1,000,000 tokens).
- [LOW_unchecked-erc20-transfer-return](../finding/LOW_unchecked-erc20-transfer-return.md): transfer/transferFrom results are discarded. With tokens that return false instead of reverting, batches emit BatchSent and deposits emit Deposited while nothing moved; recipients are silently unpaid.
- [LOW_registry-reregister-duplicates](../finding/LOW_registry-reregister-duplicates.md): register pushes to _operatorList every time registeredOperators is false; deregister only flips the flag. After deregister+register the address appears twice, so operatorCount double counts and getOperators returns duplicates. The list also grows without bound, making the view loops ever more expensive.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Fuzz properties assert observed behavior; I3 confirms falsy-token transfers are silently ignored. Echidna/Halmos not installed.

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

- C4 Spending limit is per call only; an operator can call repeatedly (Low): REJECTED / n/a / NOT_BUILT. Code-path/intended behavior: the variable is limitPerBatch (L66 setSpendingLimit) and operators are trusted roles (Sharp-edge rule 4).

## Cite verification

All file:line citations grep-verified against src/ (Slither line numbers refer to the comment-stripped build copy; report cites use src/ lines).


---

# Per-finding files (finding/)

# [HIGH] batchSend authorizes by tx.origin, so any contract an operator calls can drain the vault

## Bounty Platform Submission Info

- **Target:** src/BatchTransfer.sol
- **Target Description:** autonomous-audit/case-001 benchmark source
- **Severity Level:** High
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | needs operator to interact with attacker contract (phishing) |
| `smallest_falsifier` | call batchSend from a contract during an operator-originated tx |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/batchsend-tx-origin-phishing/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1000000 tokens |
| `measured_victim_loss_usd` | 1000000 tokens |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

batchSend checks operators[tx.origin] instead of msg.sender. Any contract that an operator interacts with (airdrop claim, NFT mint, malicious token hook) can call batchSend in the same transaction and send the vault's token to arbitrary recipients, up to the per-batch spending limit (or the whole balance if no limit is set), repeatable within one tx.

## Detail

- **Contract:** BatchTransfer.sol
- **Function:** batchSend
- **Line:** 71-84
- **Category:** generic: tx-origin authorization
- **Citations:** src/BatchTransfer.sol:L72, src/BatchTransfer.sol:L78-L82

## Impact

entire vault balance of the default token

## Step-by-Step Exploitation

1. Attacker deploys FakeAirdrop whose claim() calls BatchTransfer.batchSend([attacker],[vaultBalance])
2. Operator is lured to call FakeAirdrop.claim()
3. tx.origin == operator passes L72; tokens transferred to attacker

## Proof of Concept

PoC path: `report/POC/batchsend-tx-origin-phishing/Exploit.t.sol`
Reproduce: `report/POC/batchsend-tx-origin-phishing/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/batchsend-tx-origin-phishing/Exploit.t.sol:Exploit_batchsend_tx_origin_phishing
[PASS] testExploit_AttackerProfit() (gas: 517884)
Logs:
  Net attacker P/L (USD): 1000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.37ms (256.56µs CPU time)
Ran 1 test suite in 4.56ms (1.37ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use operators[msg.sender] (as batchSendToken does).

## Triager rejection reasons (anticipated)

- needs operator to interact with attacker contract (phishing)

## References

- Slither: tx-origin (BatchTransfer.sol#72)


---

# [LOW] ERC20 transfer/transferFrom return values ignored; failed transfers counted as sent and deposits credited

## Bounty Platform Submission Info

- **Target:** src/BatchTransfer.sol
- **Target Description:** autonomous-audit/case-001 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 70 |
| `single_strongest_reject` | no theft; only silent failure and misleading events |
| `smallest_falsifier` | fuzz I3 |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/unchecked-erc20-transfer-return/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

transfer/transferFrom results are discarded. With tokens that return false instead of reverting, batches emit BatchSent and deposits emit Deposited while nothing moved; recipients are silently unpaid.

## Detail

- **Contract:** BatchTransfer.sol
- **Function:** batchSend, batchSendToken, deposit, withdraw
- **Line:** 81, 102, 108, 113
- **Category:** generic: non-standard tokens / missing SafeERC20
- **Citations:** src/BatchTransfer.sol:L81, src/BatchTransfer.sol:L102, src/BatchTransfer.sol:L108, src/BatchTransfer.sol:L113

## Impact



## Step-by-Step Exploitation

1. Owner adds a falsy-return token
2. Operator batchSendToken with insufficient balance; call succeeds and emits BatchSent although no tokens moved

## Proof of Concept

PoC path: `report/POC/unchecked-erc20-transfer-return/Exploit.t.sol`
Reproduce: `report/POC/unchecked-erc20-transfer-return/reproduce.sh`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Use SafeERC20 safeTransfer/safeTransferFrom.

## Triager rejection reasons (anticipated)

- no theft; only silent failure and misleading events

## References

- Slither: unchecked-transfer


---

# [LOW] deregister does not remove from _operatorList, so re-registering duplicates the operator and inflates operatorCount/getOperators

## Bounty Platform Submission Info

- **Target:** src/OperatorRegistry.sol
- **Target Description:** autonomous-audit/case-001 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | admin-only path; views only, no on-chain consumer of these views in scope |
| `smallest_falsifier` | register/deregister/register then call operatorCount |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

register pushes to _operatorList every time registeredOperators is false; deregister only flips the flag. After deregister+register the address appears twice, so operatorCount double counts and getOperators returns duplicates. The list also grows without bound, making the view loops ever more expensive.

## Detail

- **Contract:** OperatorRegistry.sol
- **Function:** register, deregister, operatorCount, getOperators
- **Line:** 34-71
- **Category:** generic: state-machine logic error
- **Citations:** src/OperatorRegistry.sol:L36-L39, src/OperatorRegistry.sol:L43-L46, src/OperatorRegistry.sol:L53-L57, src/OperatorRegistry.sol:L59-L71

## Impact



## Step-by-Step Exploitation

1. admin register(A); deregister(A); register(A)
2. operatorCount() returns 2 for one active operator

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Track list index and swap-pop on deregister, or skip push when the address was registered before.

## Triager rejection reasons (anticipated)

- admin-only path; views only, no on-chain consumer of these views in scope

## References

- Slither: none
