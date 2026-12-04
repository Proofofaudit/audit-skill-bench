# Security audit report: MetaTransferGateway + TokenRegistry (autonomous-audit case-006)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark autonomous-audit/case-006)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 224 total lines.
- **Raw findings produced by vuln-hunter**: 5.
- **Findings surviving skeptical-triager (Phase 6.5)**: 5.
- **Findings surviving PoC severity recalibration (Phase 8)**: 5.
- **Findings recommended for bounty submission**: 3.
- **Headline exploit attacker P/L**: +197,999 tokens from replaying two signed 1,000-token payments
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/MetaTransferGateway.sol | undeployed | 114 | n/a |
| src/TokenRegistry.sol | undeployed | 79 | n/a |
| src/interfaces/IMetaTransfer.sol | undeployed | 31 | n/a |

## Findings summary

Findings: 5 (Critical: 1, High: 1, Medium: 1, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | No nonce or used-digest tracking: any signed transfer can be replayed until the deadline | MetaTransferGateway.sol | PASSING | 95 |
| 2 | High | EIP-712 Transfer struct omits the token, so a signature for one token is valid for every allowed token | MetaTransferGateway.sol | PASSING | 85 |
| 3 | Medium | executeTransfer signs a raw hash without chainId or contract address: valid on other gateway deployments and chains | MetaTransferGateway.sol | PASSING | 75 |
| 4 | Low | TokenRegistry.dailyTransferLimit is never checked by the gateway | TokenRegistry.sol | NOT_BUILT | 75 |
| 5 | Low | executeTransfer reverts when amount < relayerFee and ignores transferFrom return values | MetaTransferGateway.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_signature-replay-no-nonce](../finding/CRITICAL_signature-replay-no-nonce.md): Neither digest includes a nonce and no signature is marked used. Anyone can resubmit one signed transfer repeatedly before the deadline, each time pulling amount from the signer up to allowance and balance.
- [HIGH_token-not-in-signed-struct](../finding/HIGH_token-not-in-signed-struct.md): TRANSFER_TYPEHASH covers from, to, amount, deadline but not tokenAddr. The relayer chooses tokenAddr freely, so a signature meant for a cheap token moves the same amount of any other allowed token the signer approved.
- [MEDIUM_legacy-digest-no-domain](../finding/MEDIUM_legacy-digest-no-domain.md): digest = keccak256(abi.encodePacked(from, to, amount, deadline)) with eth_sign prefix; DOMAIN_SEPARATOR is not used, so the signature replays on any other MetaTransferGateway (other chain or redeploy) where the signer has an allowance.
- [LOW_daily-limit-not-enforced](../finding/LOW_daily-limit-not-enforced.md): The gateway only calls isAllowed; daily limits are stored but unused, so replayed or large transfers are not capped.
- [LOW_relayer-fee-underflow-and-unchecked](../finding/LOW_relayer-fee-underflow-and-unchecked.md): amount - relayerFee underflows for small amounts; admin can change relayerFee after users sign; transferFrom results are ignored (falsy tokens report success).

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (one signature, one transfer) breaks on the first run.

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

# [CRITICAL] No nonce or used-digest tracking: any signed transfer can be replayed until the deadline

## Bounty Platform Submission Info

- **Target:** src/MetaTransferGateway.sol
- **Target Description:** autonomous-audit/case-006 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 95 |
| `single_strongest_reject` | bounded by allowance and deadline |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/signature-replay-no-nonce/Exploit.t.sol |
| `measured_attacker_pl_usd` | +197,999 tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Neither digest includes a nonce and no signature is marked used. Anyone can resubmit one signed transfer repeatedly before the deadline, each time pulling amount from the signer up to allowance and balance.

## Detail

- **Contract:** MetaTransferGateway.sol
- **Function:** executeTransfer, executeTokenTransfer
- **Line:** 75-109
- **Category:** generic: signature replay
- **Citations:** src/MetaTransferGateway.sol:L84-86, src/MetaTransferGateway.sol:L103-106

## Impact



## Step-by-Step Exploitation

1. victim signs one transfer
2. attacker resubmits it N times

## Proof of Concept

PoC path: `report/POC/signature-replay-no-nonce/Exploit.t.sol`
Reproduce: `report/POC/signature-replay-no-nonce/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/signature-replay-no-nonce/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 14079166)
Logs:
  Net attacker P/L beyond the 2 signed payments (tokens): 197999
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 17.71ms (16.58ms CPU time)
Ran 1 test suite in 18.52ms (17.71ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add per-signer nonces and increment on use.

## Triager rejection reasons (anticipated)

- bounded by allowance and deadline

## References

- Slither: none


---

# [HIGH] EIP-712 Transfer struct omits the token, so a signature for one token is valid for every allowed token

## Bounty Platform Submission Info

- **Target:** src/MetaTransferGateway.sol
- **Target Description:** autonomous-audit/case-006 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | needs victim allowance on token B |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/token-not-in-signed-struct/Exploit.t.sol |
| `measured_attacker_pl_usd` | +1,000 token B |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

TRANSFER_TYPEHASH covers from, to, amount, deadline but not tokenAddr. The relayer chooses tokenAddr freely, so a signature meant for a cheap token moves the same amount of any other allowed token the signer approved.

## Detail

- **Contract:** MetaTransferGateway.sol
- **Function:** executeTokenTransfer
- **Line:** 93-109
- **Category:** generic: signature malleability of intent
- **Citations:** src/MetaTransferGateway.sol:L22-24, src/MetaTransferGateway.sol:L103

## Impact



## Step-by-Step Exploitation

1. victim signs a token-A transfer
2. relayer submits it with tokenAddr = token B

## Proof of Concept

PoC path: `report/POC/token-not-in-signed-struct/Exploit.t.sol`
Reproduce: `report/POC/token-not-in-signed-struct/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/token-not-in-signed-struct/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 128108)
Logs:
  Token B taken without a token-B signature: 1000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 2.27ms (718.90µs CPU time)
Ran 1 test suite in 5.34ms (2.27ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Add address token to the typehash and struct.

## Triager rejection reasons (anticipated)

- needs victim allowance on token B

## References

- Slither: none


---

# [MEDIUM] executeTransfer signs a raw hash without chainId or contract address: valid on other gateway deployments and chains

## Bounty Platform Submission Info

- **Target:** src/MetaTransferGateway.sol
- **Target Description:** autonomous-audit/case-006 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | needs allowance on the second deployment |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/legacy-digest-no-domain/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

digest = keccak256(abi.encodePacked(from, to, amount, deadline)) with eth_sign prefix; DOMAIN_SEPARATOR is not used, so the signature replays on any other MetaTransferGateway (other chain or redeploy) where the signer has an allowance.

## Detail

- **Contract:** MetaTransferGateway.sol
- **Function:** executeTransfer
- **Line:** 75-91
- **Category:** generic: cross-domain replay
- **Citations:** src/MetaTransferGateway.sol:L84-85

## Impact



## Step-by-Step Exploitation

1. victim signs for gateway G1
2. attacker submits on G2

## Proof of Concept

PoC path: `report/POC/legacy-digest-no-domain/Exploit.t.sol`
Reproduce: `report/POC/legacy-digest-no-domain/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/legacy-digest-no-domain/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 1865795)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.66ms (599.38µs CPU time)
Ran 1 test suite in 4.29ms (1.66ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use the EIP-712 domain digest in executeTransfer too.

## Triager rejection reasons (anticipated)

- needs allowance on the second deployment

## References

- Slither: none


---

# [LOW] TokenRegistry.dailyTransferLimit is never checked by the gateway

## Bounty Platform Submission Info

- **Target:** src/TokenRegistry.sol
- **Target Description:** autonomous-audit/case-006 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | limit may be informational |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The gateway only calls isAllowed; daily limits are stored but unused, so replayed or large transfers are not capped.

## Detail

- **Contract:** TokenRegistry.sol
- **Function:** registerToken, setDailyLimit
- **Line:** 35-54
- **Category:** generic
- **Citations:** src/TokenRegistry.sol:L39, src/TokenRegistry.sol:L50-54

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

Track per-token daily volume in the gateway.

## Triager rejection reasons (anticipated)

- limit may be informational

## References

- Slither: none


---

# [LOW] executeTransfer reverts when amount < relayerFee and ignores transferFrom return values

## Bounty Platform Submission Info

- **Target:** src/MetaTransferGateway.sol
- **Target Description:** autonomous-audit/case-006 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin trusted |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

amount - relayerFee underflows for small amounts; admin can change relayerFee after users sign; transferFrom results are ignored (falsy tokens report success).

## Detail

- **Contract:** MetaTransferGateway.sol
- **Function:** executeTransfer
- **Line:** 88-89
- **Category:** generic
- **Citations:** src/MetaTransferGateway.sol:L88-89, src/MetaTransferGateway.sol:L107

## Impact



## Step-by-Step Exploitation

1. admin raises fee

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Include fee in the signed message; use SafeERC20.

## Triager rejection reasons (anticipated)

- admin trusted

## References

- Slither: unchecked-transfer
