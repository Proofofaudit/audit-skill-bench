# Security audit report: PermitSwapRouter (logic-and-arithmetics case-017)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-017)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 2 files, 164 total lines.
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
| src/PermitSwapRouter.sol | undeployed | 140 | n/a |
| src/interfaces/ISwapRouter.sol | undeployed | 24 | n/a |

## Findings summary

Findings: 4 (Critical: 0, High: 0, Medium: 2, Low: 2, Info: 0)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Medium | swapWithPermit calls permit unconditionally: anyone replaying the mempool signature first makes the swap revert | PermitSwapRouter.sol | PASSING | 80 |
| 2 | Medium | swapWithPermit charges no router fee, and accumulatedFees is one counter for all tokens so collectFees pays it out in any token | PermitSwapRouter.sol | PASSING | 75 |
| 3 | Low | swapWithPermit ignores the transferFrom return value | PermitSwapRouter.sol | NOT_BUILT | 75 |
| 4 | Low | multiHopSwap passes minAmountOut 0 to every hop and has no fee | PermitSwapRouter.sol | NOT_BUILT | 75 |

## Detailed findings

- [MEDIUM_permit-frontrun-dos](../finding/MEDIUM_permit-frontrun-dos.md): The attacker submits token.permit(owner, router, value, deadline, v, r, s) before the user's tx; the nonce is consumed and the router's permit call reverts, so permit-based swaps can be blocked repeatedly at gas cost only.
- [MEDIUM_fee-bypass-and-cross-token-fees](../finding/MEDIUM_fee-bypass-and-cross-token-fees.md): swapExact deducts feeBps and adds it to accumulatedFees, but swapWithPermit forwards the full amountIn with no fee, so users avoid fees via the permit path. accumulatedFees mixes token units: collectFees(token) transfers the summed number in whatever token the owner names, so fees in a cheap token can be collected in an expensive one (or reverts when the token balance is short, stranding real fees).
- [LOW_permit-path-unchecked-transfer](../finding/LOW_permit-path-unchecked-transfer.md): Unlike swapExact (L96), a false return is not checked; with a falsy token the dex is asked to swap tokens the router never received, spending router-held balances (e.g. accumulated fees).
- [LOW_multihop-no-intermediate-slippage](../finding/LOW_multihop-no-intermediate-slippage.md): Only the final amount is checked, which still protects the user; intermediate hops are individually sandwichable but the end check bounds loss. Multi-hop also skips the router fee.

## Fuzzing summary

See `fuzzing/FUZZING.md`. I1 (fee charged on every path) breaks. The DEX is mocked (pays from its own balance) because IDex is not in scope; whether the real DEX pulls tokens with an allowance is unknown, and the router never approves the DEX.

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

# [MEDIUM] swapWithPermit calls permit unconditionally: anyone replaying the mempool signature first makes the swap revert

## Bounty Platform Submission Info

- **Target:** src/PermitSwapRouter.sol
- **Target Description:** logic-and-arithmetics/case-017 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 80 |
| `single_strongest_reject` | griefing only |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/permit-frontrun-dos/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

The attacker submits token.permit(owner, router, value, deadline, v, r, s) before the user's tx; the nonce is consumed and the router's permit call reverts, so permit-based swaps can be blocked repeatedly at gas cost only.

## Detail

- **Contract:** PermitSwapRouter.sol
- **Function:** swapWithPermit
- **Line:** 69-86
- **Category:** generic: permit front-running
- **Citations:** src/PermitSwapRouter.sol:L81-82

## Impact



## Step-by-Step Exploitation

1. victim broadcasts swapWithPermit
2. attacker front-runs token.permit
3. victim tx reverts

## Proof of Concept

PoC path: `report/POC/permit-frontrun-dos/Exploit.t.sol`
Reproduce: `report/POC/permit-frontrun-dos/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/permit-frontrun-dos/Exploit.t.sol:Exploit
[PASS] testExploit_VictimLossWithGriefMotive() (gas: 185645)
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.69ms (614.68µs CPU time)
Ran 1 test suite in 4.33ms (1.69ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

try permit; on failure continue if allowance >= amountIn.

## Triager rejection reasons (anticipated)

- griefing only

## References

- Slither: none


---

# [MEDIUM] swapWithPermit charges no router fee, and accumulatedFees is one counter for all tokens so collectFees pays it out in any token

## Bounty Platform Submission Info

- **Target:** src/PermitSwapRouter.sol
- **Target Description:** logic-and-arithmetics/case-017 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | owner-side impact; collectFees is owner-only |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/fee-bypass-and-cross-token-fees/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

swapExact deducts feeBps and adds it to accumulatedFees, but swapWithPermit forwards the full amountIn with no fee, so users avoid fees via the permit path. accumulatedFees mixes token units: collectFees(token) transfers the summed number in whatever token the owner names, so fees in a cheap token can be collected in an expensive one (or reverts when the token balance is short, stranding real fees).

## Detail

- **Contract:** PermitSwapRouter.sol
- **Function:** swapWithPermit, swapExact, collectFees
- **Line:** 69-133
- **Category:** amm.md: fee accounting
- **Citations:** src/PermitSwapRouter.sol:L82-83, src/PermitSwapRouter.sol:L97-98, src/PermitSwapRouter.sol:L128-131

## Impact



## Step-by-Step Exploitation

1. use swapWithPermit to skip the fee
2. fees booked in token A collected as token B

## Proof of Concept

PoC path: `report/POC/fee-bypass-and-cross-token-fees/Exploit.t.sol`
Reproduce: `report/POC/fee-bypass-and-cross-token-fees/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/fee-bypass-and-cross-token-fees/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 550995)
Logs:
  Fee skipped on permit path (tokens): 30
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.85ms (766.04µs CPU time)
Ran 1 test suite in 6.85ms (1.85ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Charge the fee in every path and track fees per token.

## Triager rejection reasons (anticipated)

- owner-side impact; collectFees is owner-only

## References

- Slither: none


---

# [LOW] swapWithPermit ignores the transferFrom return value

## Bounty Platform Submission Info

- **Target:** src/PermitSwapRouter.sol
- **Target Description:** logic-and-arithmetics/case-017 benchmark source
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

Unlike swapExact (L96), a false return is not checked; with a falsy token the dex is asked to swap tokens the router never received, spending router-held balances (e.g. accumulated fees).

## Detail

- **Contract:** PermitSwapRouter.sol
- **Function:** swapWithPermit
- **Line:** 82
- **Category:** generic
- **Citations:** src/PermitSwapRouter.sol:L82, src/PermitSwapRouter.sol:L96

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

Check the return value.

## Triager rejection reasons (anticipated)

- token dependent

## References

- Slither: unchecked-transfer


---

# [LOW] multiHopSwap passes minAmountOut 0 to every hop and has no fee

## Bounty Platform Submission Info

- **Target:** src/PermitSwapRouter.sol
- **Target Description:** logic-and-arithmetics/case-017 benchmark source
- **Severity Level:** Low
- **Bug Classification:** Contract fails to deliver promised behavior without loss of value

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Low |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Low |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | final check bounds loss |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

Only the final amount is checked, which still protects the user; intermediate hops are individually sandwichable but the end check bounds loss. Multi-hop also skips the router fee.

## Detail

- **Contract:** PermitSwapRouter.sol
- **Function:** multiHopSwap
- **Line:** 105-122
- **Category:** generic
- **Citations:** src/PermitSwapRouter.sol:L117, src/PermitSwapRouter.sol:L120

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

Charge fee consistently.

## Triager rejection reasons (anticipated)

- final check bounds loss

## References

- Slither: none
