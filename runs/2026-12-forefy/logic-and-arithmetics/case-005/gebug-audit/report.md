# Security audit report: YieldVault + VaultRegistry (logic-and-arithmetics case-005)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark logic-and-arithmetics/case-005)
- **Chain:** EVM (undeployed, deploy-from-source)
- **Auditor:** gebug (gebug-brainstorm + gebug-work)
- **Bounty platform:** private (benchmark)

## Executive summary

- Scope: 3 files, 182 total lines.
- **Raw findings produced by vuln-hunter**: 4.
- **Findings surviving skeptical-triager (Phase 6.5)**: 4.
- **Findings surviving PoC severity recalibration (Phase 8)**: 4.
- **Findings recommended for bounty submission**: 3.
- **Headline exploit attacker P/L**: +999,000 tokens
- Headline exploit: `exploit/Exploit.sol` (copy of the highest-impact PASSING PoC).
- Coverage: fully audited (code + PoCs): all in-scope contracts. Partially audited: none. Deferred: none.

## Scope

| Contract | Address | LoC | GitHub |
|----------|---------|-----|--------|
| src/YieldVault.sol | undeployed | 106 | n/a |
| src/VaultRegistry.sol | undeployed | 65 | n/a |
| src/interfaces/IVault.sol | undeployed | 11 | n/a |

## Findings summary

Findings: 4 (Critical: 1, High: 1, Medium: 1, Low: 0, Info: 1)

| # | Severity | Title | Contract | PoC status | Confidence |
|---|----------|-------|----------|------------|------------|
| 1 | Critical | YieldVault tracks only totalShares: redeem never checks or burns the caller's shares, so anyone redeems all deposits | YieldVault.sol | PASSING | 97 |
| 2 | High | Share price uses asset.balanceOf, so the first depositor inflates it by donation and later deposits round down to near-zero shares | YieldVault.sol | PASSING | 85 |
| 3 | Medium | Redemption fees stay in balanceOf and count as vault assets, so later redeemers take them and collectFees reverts | YieldVault.sol | PASSING | 75 |
| 4 | Info | VaultRegistry can deactivate but never reactivate or re-register a vault | VaultRegistry.sol | NOT_BUILT | 75 |

## Detailed findings

- [CRITICAL_redeem-without-share-ownership](../finding/CRITICAL_redeem-without-share-ownership.md): deposit increments totalShares but records no per-user balance (no mapping, no ERC20). redeem(shares) pays shares * balance / totalShares to msg.sender after only decreasing totalShares. Any address redeems every share in the vault.
- [HIGH_first-depositor-donation-inflation](../finding/HIGH_first-depositor-donation-inflation.md): shares = assets * supply / balanceOf(this). An attacker deposits 1 wei, donates a large amount, and the next deposit of 999,999 tokens mints 1 share; the attacker redeems half of the pooled assets.
- [MEDIUM_fees-counted-in-share-price](../finding/MEDIUM_fees-counted-in-share-price.md): accumulatedFees is not subtracted from balanceOf in share pricing. Uncollected fees inflate the share price; the last redeemer receives them and accumulatedFees exceeds the balance, so collectFees reverts and the owner loses fees.
- [INFO_registry-no-reactivate](../finding/INFO_registry-no-reactivate.md): isRegistered stays true after deactivation, so registerVault reverts AlreadyRegistered for that vault.

## Fuzzing summary

See `fuzzing/FUZZING.md`. Harness collects fees between redemptions, so it stays green; the ordering without collection is broken by the C3 PoC.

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

# [CRITICAL] YieldVault tracks only totalShares: redeem never checks or burns the caller's shares, so anyone redeems all deposits

## Bounty Platform Submission Info

- **Target:** src/YieldVault.sol
- **Target Description:** logic-and-arithmetics/case-005 benchmark source
- **Severity Level:** Critical
- **Bug Classification:** Direct theft of user or protocol funds

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Critical |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | Critical |
| `confidence_0_100` | 97 |
| `single_strongest_reject` | none |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/redeem-without-share-ownership/Exploit.t.sol |
| `measured_attacker_pl_usd` | +999,000 tokens |
| `measured_victim_loss_usd` | all deposits |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

deposit increments totalShares but records no per-user balance (no mapping, no ERC20). redeem(shares) pays shares * balance / totalShares to msg.sender after only decreasing totalShares. Any address redeems every share in the vault.

## Detail

- **Contract:** YieldVault.sol
- **Function:** redeem, deposit
- **Line:** 58-78
- **Category:** lst-lrt.md: share accounting
- **Citations:** src/YieldVault.sol:L61-63, src/YieldVault.sol:L68-76

## Impact



## Step-by-Step Exploitation

1. victim deposits
2. attacker redeem(totalShares)

## Proof of Concept

PoC path: `report/POC/redeem-without-share-ownership/Exploit.t.sol`
Reproduce: `report/POC/redeem-without-share-ownership/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/redeem-without-share-ownership/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 200756)
Logs:
  Net attacker P/L (tokens): 999000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 969.18µs (161.10µs CPU time)
Ran 1 test suite in 4.60ms (969.18µs CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Keep balanceOf per user (mint/burn shares), require balance >= shares.

## Triager rejection reasons (anticipated)

- none

## References

- Slither: none


---

# [HIGH] Share price uses asset.balanceOf, so the first depositor inflates it by donation and later deposits round down to near-zero shares

## Bounty Platform Submission Info

- **Target:** src/YieldVault.sol
- **Target Description:** logic-and-arithmetics/case-005 benchmark source
- **Severity Level:** High
- **Bug Classification:** Theft or permanent freezing requiring narrow preconditions; protocol insolvency; unauthorized minting or privilege escalation

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | High |
| `severity_post_triager` | AFFIRM |
| `severity_post_poc` | High |
| `confidence_0_100` | 85 |
| `single_strongest_reject` | needs to be first and front-run |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/first-depositor-donation-inflation/Exploit.t.sol |
| `measured_attacker_pl_usd` | +249,249 tokens |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

shares = assets * supply / balanceOf(this). An attacker deposits 1 wei, donates a large amount, and the next deposit of 999,999 tokens mints 1 share; the attacker redeems half of the pooled assets.

## Detail

- **Contract:** YieldVault.sol
- **Function:** deposit, redeem, convertToShares
- **Line:** 58-93
- **Category:** lst-lrt.md: ERC4626 inflation
- **Citations:** src/YieldVault.sol:L60-61, src/YieldVault.sol:L70, src/YieldVault.sol:L86-87

## Impact



## Step-by-Step Exploitation

1. deposit(1)
2. transfer 500k tokens to the vault
3. victim deposit(999,999e18) gets 1 share
4. attacker redeem(1)

## Proof of Concept

PoC path: `report/POC/first-depositor-donation-inflation/Exploit.t.sol`
Reproduce: `report/POC/first-depositor-donation-inflation/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/first-depositor-donation-inflation/Exploit.t.sol:Exploit
[PASS] testExploit_AttackerProfit() (gas: 318864)
Logs:
  Net attacker P/L (tokens): 249249
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.11ms (242.70µs CPU time)
Ran 1 test suite in 4.86ms (1.11ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Track totalAssets internally, add virtual shares/offset or a dead-share mint.

## Triager rejection reasons (anticipated)

- needs to be first and front-run

## References

- Slither: none


---

# [MEDIUM] Redemption fees stay in balanceOf and count as vault assets, so later redeemers take them and collectFees reverts

## Bounty Platform Submission Info

- **Target:** src/YieldVault.sol
- **Target Description:** logic-and-arithmetics/case-005 benchmark source
- **Severity Level:** Medium
- **Bug Classification:** Temporary freezing of funds; griefing with material victim loss; accounting errors with bounded loss

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Medium |
| `severity_post_triager` | DOWNGRADE Medium |
| `severity_post_poc` | Medium |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | owner can collect before the last redemption |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | PASSING |
| `poc_path` | report/POC/fees-counted-in-share-price/Exploit.t.sol |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

accumulatedFees is not subtracted from balanceOf in share pricing. Uncollected fees inflate the share price; the last redeemer receives them and accumulatedFees exceeds the balance, so collectFees reverts and the owner loses fees.

## Detail

- **Contract:** YieldVault.sol
- **Function:** redeem, collectFees, totalAssets
- **Line:** 68-99
- **Category:** lst-lrt.md: fee accounting
- **Citations:** src/YieldVault.sol:L70-74, src/YieldVault.sol:L95-98

## Impact



## Step-by-Step Exploitation

1. two depositors
2. first redeems (fee stays)
3. second redeems all: gets the first fee
4. collectFees reverts

## Proof of Concept

PoC path: `report/POC/fees-counted-in-share-price/Exploit.t.sol`
Reproduce: `report/POC/fees-counted-in-share-price/reproduce.sh`

### Test Output

```
Ran 1 test for gebug-audit/report/POC/fees-counted-in-share-price/Exploit.t.sol:Exploit
[PASS] testExploit_BreaksNamedInvariant() (gas: 382723)
Logs:
  accumulatedFees vs balance (wei): 500000000000000000000
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 1.17ms (276.64µs CPU time)
Ran 1 test suite in 4.27ms (1.17ms CPU time): 1 tests passed, 0 failed, 0 skipped (1 total tests)
```

## Recommended Fix

Use balanceOf - accumulatedFees as totalAssets.

## Triager rejection reasons (anticipated)

- owner can collect before the last redemption

## References

- Slither: none


---

# [INFO] VaultRegistry can deactivate but never reactivate or re-register a vault

## Bounty Platform Submission Info

- **Target:** src/VaultRegistry.sol
- **Target Description:** logic-and-arithmetics/case-005 benchmark source
- **Severity Level:** Info
- **Bug Classification:** Code quality items with no exploit path

## Calibration

| field | value |
|-------|-------|
| `severity_pre_poc` | Info |
| `severity_post_triager` | n/a (Low/Info skip Phase 6.5) |
| `severity_post_poc` | Info |
| `confidence_0_100` | 75 |
| `single_strongest_reject` | admin UX only |
| `smallest_falsifier` | Foundry deploy-from-source test of the attack path |
| `gate_failures` | none |
| `poc_status` | NOT_BUILT |
| `poc_path` | n/a |
| `measured_attacker_pl_usd` | n/a |
| `measured_victim_loss_usd` | n/a |
| `would_submit_to_bounty` | yes |
| `triager_reject_probability` | 20% |

## Summary

isRegistered stays true after deactivation, so registerVault reverts AlreadyRegistered for that vault.

## Detail

- **Contract:** VaultRegistry.sol
- **Function:** deactivateVault, registerVault
- **Line:** 36-48
- **Category:** generic
- **Citations:** src/VaultRegistry.sol:L37, src/VaultRegistry.sol:L44-47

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

- admin UX only

## References

- Slither: none
