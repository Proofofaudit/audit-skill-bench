# Security audit report: DEXRouter (logic-and-arithmetics case-008)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-008)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 170 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 3.
- **Headline exploit attacker P/L**: n/a (highest severity Medium)
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/DEXRouter.sol | undeployed | 150 | n/a |
| src/interfaces/IDEX.sol | undeployed | 20 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 3, Low: 1, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | swapWithPermit checks block.timestamp >= deadline: valid swaps revert and expired ones execute | DEXRouter.sol | PASSING | 85 |
| 2 | Medium | swapWithPermitAndSig calls permit unconditionally, so anyone front-running the signature makes the swap revert | DEXRouter.sol | PASSING | 80 |
| 3 | Medium | swapExactTokensForTokens moves no tokens but books fees; real fees from swapWithPermitAndSig are not booked, so collectFees is wrong or reverts | DEXRouter.sol | PASSING | 75 |
| 4 | Low | Constructor accepts any feeBps; values above 10000 make every swap underflow | DEXRouter.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_swapwithpermit-inverted-deadline](../finding/MEDIUM_swapwithpermit-inverted-deadline.md): The deadline comparison is inverted relative to swapExactTokensForTokens (L81) and swapWithPermitAndSig (L116). Users with a future deadline always get 'not ready'; stale transactions with past deadlines are accepted, removing deadline protection. It also ignores feeBps and uses a hardcoded 3%.
- [MEDIUM_permit-frontrun-dos](../finding/MEDIUM_permit-frontrun-dos.md): The permit signature is visible in the mempool. An attacker submits token.permit with it first; the nonce is consumed and the router's permit call reverts, so the user's swap fails every time (cheap, repeatable griefing).
- [MEDIUM_phantom-fees-no-token-transfer](../finding/MEDIUM_phantom-fees-no-token-transfer.md): swapExactTokensForTokens never transfers tokens, so anyone inflates accumulatedFees for free. swapWithPermitAndSig keeps amountIn - amountOut in the router without incrementing accumulatedFees and returns tokenIn (not path[last]) to the user, so no swap happens. collectFees transfers the single global counter in an arbitrary token: after inflation it reverts and real fees are stuck.
- [LOW_constructor-fee-unbounded](../finding/LOW_constructor-fee-unbounded.md): setFeeBps caps at 1000 but the constructor does not.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (fees booked == fee tokens held) breaks on the first input.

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

# [MEDIUM] swapWithPermit checks block.timestamp >= deadline: valid swaps revert and expired ones execute

## Bounty Platform Submission Info

- **Target:** src/DEXRouter.sol
- **Target Description:** logic-and-arithmetics/case-008 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | function moves no tokens today |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/swapwithpermit-inverted-deadline/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The deadline comparison is inverted relative to swapExactTokensForTokens (L81) and swapWithPermitAndSig (L116). Users with a future deadline always get 'not ready'; stale transactions with past deadlines are accepted, removing deadline protection. It also ignores feeBps and uses a hardcoded 3%.

## Detail

- **Contract:** DEXRouter.sol
- **Function:** swapWithPermit
- **Line:** 90-102
- **Category:** amm.md: deadline / slippage
- **Citations:** src/DEXRouter.sol:L97

## Impact



## Step-by-Step Exploitation

1. call with deadline in the future: reverts
2. call with a past deadline: executes

## Proof of Concept

PoC path: `report/POC/swapwithpermit-inverted-deadline/Exploit.t.sol`
Reproduce: `report/POC/swapwithpermit-inverted-deadline/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/swapwithpermit-inverted-deadline/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 107211)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.16ms (139.69µs CPU time)
Ran 1 test suite in 4.76ms (1.16ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

require(block.timestamp <= deadline); use feeBps.

## Triager rejection reasons (anticipated)

- function moves no tokens today

## References

- Slither: none


---

# [MEDIUM] swapWithPermitAndSig calls permit unconditionally, so anyone front-running the signature makes the swap revert

## Bounty Platform Submission Info

- **Target:** src/DEXRouter.sol
- **Target Description:** logic-and-arithmetics/case-008 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | griefing only; allowance is set to the router anyway |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/permit-frontrun-dos/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The permit signature is visible in the mempool. An attacker submits token.permit with it first; the nonce is consumed and the router's permit call reverts, so the user's swap fails every time (cheap, repeatable griefing).

## Detail

- **Contract:** DEXRouter.sol
- **Function:** swapWithPermitAndSig
- **Line:** 104-124
- **Category:** generic: permit front-running
- **Citations:** src/DEXRouter.sol:L118-119

## Impact



## Step-by-Step Exploitation

1. victim broadcasts swapWithPermitAndSig
2. attacker front-runs token.permit with the same v,r,s
3. victim tx reverts

## Proof of Concept

PoC path: `report/POC/permit-frontrun-dos/Exploit.t.sol`
Reproduce: `report/POC/permit-frontrun-dos/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/permit-frontrun-dos/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLossWithGriefMotive() (gas: 191796)
Logs:
  Victim swap reverted; attacker cost (gas only): 1
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.64ms (647.25µs CPU time)
Ran 1 test suite in 4.89ms (1.64ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Wrap permit in try/catch and continue if allowance is already sufficient.

## Triager rejection reasons (anticipated)

- griefing only; allowance is set to the router anyway

## References

- Slither: none


---

# [MEDIUM] swapExactTokensForTokens moves no tokens but books fees; real fees from swapWithPermitAndSig are not booked, so collectFees is wrong or reverts

## Bounty Platform Submission Info

- **Target:** src/DEXRouter.sol
- **Target Description:** logic-and-arithmetics/case-008 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | owner could still be given a fixed version; funds are protocol fees |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/phantom-fees-no-token-transfer/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

swapExactTokensForTokens never transfers tokens, so anyone inflates accumulatedFees for free. swapWithPermitAndSig keeps amountIn - amountOut in the router without incrementing accumulatedFees and returns tokenIn (not path[last]) to the user, so no swap happens. collectFees transfers the single global counter in an arbitrary token: after inflation it reverts and real fees are stuck.

## Detail

- **Contract:** DEXRouter.sol
- **Function:** swapExactTokensForTokens, swapWithPermitAndSig, collectFees
- **Line:** 74-143
- **Category:** amm.md: swap accounting
- **Citations:** src/DEXRouter.sol:L83-86, src/DEXRouter.sol:L120-122, src/DEXRouter.sol:L138-141

## Impact



## Step-by-Step Exploitation

1. user swaps via swapWithPermitAndSig (fee kept, untracked)
2. attacker swapExactTokensForTokens(1e30) with no tokens
3. collectFees reverts

## Proof of Concept

PoC path: `report/POC/phantom-fees-no-token-transfer/Exploit.t.sol`
Reproduce: `report/POC/phantom-fees-no-token-transfer/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/phantom-fees-no-token-transfer/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLossWithGriefMotive() (gas: 299024)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.43ms (636.33µs CPU time)
Ran 1 test suite in 5.01ms (1.43ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Implement token transfers and pair swaps; track fees per token.

## Triager rejection reasons (anticipated)

- owner could still be given a fixed version; funds are protocol fees

## References

- Slither: none


---

# [LOW] Constructor accepts any feeBps; values above 10000 make every swap underflow

## Bounty Platform Submission Info

- **Target:** src/DEXRouter.sol
- **Target Description:** logic-and-arithmetics/case-008 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | deployer error |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

setFeeBps caps at 1000 but the constructor does not.

## Detail

- **Contract:** DEXRouter.sol
- **Function:** constructor
- **Line:** 69-72
- **Category:** generic
- **Citations:** src/DEXRouter.sol:L69-72, src/DEXRouter.sol:L146

## Impact



## Step-by-Step Exploitation

1. deploy with feeBps > 10000

## Proof of Concept

PoC path: `n/a`
Reproduce: `n/a`

### Test Output

```
not built (Low/Info: PoC not required)
```

## Recommended Fix

Apply the same cap in the constructor.

## Triager rejection reasons (anticipated)

- deployer error

## References

- Slither: none
