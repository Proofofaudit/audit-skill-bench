# SECURE DEVELOPMENT WORKFLOW REPORT — Kinetiq (kHYPE liquid staking)

Skill: trailofbits/skills `building-secure-contracts:secure-workflow-guide` (5-step workflow), with
`entry-point-analyzer` and `token-integration-analyzer` where the workflow refers to them.
Platform: Solidity 0.8.x, Foundry, via-IR. Scope: `scope.txt` (9 files, 2664 lines). Raw output: `artifacts/`.

---

## STEP 1: KNOWN SECURITY ISSUES

Command: `slither . --exclude-dependencies --filter-paths "lib/|test/|script/"` (artifacts/slither.txt, slither.json).
109 results; in scope: 3 High, 33 Medium, 37 Low, 31 Informational.

| Impact | Detector | Count | Triage |
|---|---|---|---|
| High | unchecked-transfer (kHYPE.transfer/transferFrom in StakingManager 277, 402, 935) | 3 | kHYPE is OZ ERC20 and reverts; informational (I-1) |
| Medium | reentrancy-no-eth (generatePerformance, processL1Operations, queueWithdrawal, _processL1*) | 6 | Calls go to trusted protocol contracts / L1 precompile; no exploitable reentry found |
| Medium | uninitialized-local (aggregation counters) | 9 | False positive (zero default intended) |
| Medium | unused-return (EnumerableSet/Map add/remove/set) | 18 | Benign |
| Low | calls-loop, reentrancy-benign/events, timestamp | 37 | Benign; calls-loop on L1 queue noted under L-2 |

## STEP 2: SPECIAL FEATURES

- Upgradeability: all core contracts are Initializable/UUPS-style. `slither-check-upgradeability` on StakingManager,
  ValidatorManager, OracleManager, StakingAccountant, KHYPE, PauserRegistry: one finding each ("needs to be
  initialized"); no constructor calls `_disableInitializers()` (I-3).
- ERC conformance: `slither-check-erc KHYPE --erc erc20`: conformant; approve race reported (I-3). KHYPE blocks all
  transfers, mints and burns while paused.
- Token integration: native HYPE only; kHYPE minted/burned by StakingManager via roles.

## STEP 3: VISUAL SECURITY INSPECTION

Printers: inheritance, function-summary, vars-and-auth, entry-points, human-summary (artifacts/print-*.txt).

| Contract | Public (unrestricted) | Role-restricted / contract-only |
|---|---|---|
| StakingManager | stake, receive, queueWithdrawal, confirmWithdrawal, batchConfirmWithdrawals | OPERATOR: queueL1Operations, processL1Operations, withdrawFromSpot; MANAGER: buffer/limits/delay/whitelist/pause, cancelWithdrawal, redelegateWithdrawnHYPE, resetL1OperationsQueue, setUnstakeFeeRate; ADMIN: setTreasury; TREASURY: withdrawTokenFromSpot, rescueToken; SENTINEL: executeEmergencyWithdrawal; contract-only (ValidatorManager): processValidatorWithdrawals, processValidatorRedelegation |
| ValidatorManager | none | MANAGER: activate/deactivate/reactivate, rebalanceWithdrawal, closeRebalanceRequests, setDelegation; ORACLE_MANAGER: updateValidatorPerformance, reportRewardEvent, reportSlashingEvent |
| OracleManager | none | OPERATOR: generatePerformance, setMaxPerformanceBound; MANAGER: oracle set/params; ADMIN: setSanityChecker |
| StakingAccountant | none | MANAGER: authorizeStakingManager; ADMIN: deauthorizeStakingManager; authorised managers: recordStake, recordClaim |
| KHYPE | ERC20 + permit | MINTER: mint; BURNER: burn |
| PauserRegistry | none | PAUSER / UNPAUSER / PAUSE_ALL / ADMIN |
| DefaultOracle | none | OPERATOR: updateValidatorMetrics |

vars-and-auth: `totalRewards`/`totalSlashing` (8-decimal per comments) are written only by ORACLE_MANAGER; the
exchange ratio combines them with `totalStaked`/`totalClaimed`, written from 18-decimal msg.value (H-1).

## STEP 4: SECURITY PROPERTIES

1. Exchange ratio = (staked + rewards − claimed − slashing) / Σ kHYPE supply uses one unit throughout (violated, H-1).
2. Exchange ratio computation never reverts (violated, M-1).
3. A user who queues a withdrawal bears the same slashing as holders until payout (violated, M-2).
4. Users can always queue withdrawals of their kHYPE unless the protocol is paused (violated, M-3, L-4).
5. Every slash that happens on L1 is eventually reflected in totalSlashing (violated, M-4).
6. Cancelling a withdrawal restores buffer and delegation to the pre-queue state (violated, M-5).

Fuzzing: Echidna/Medusa not installed and the code depends on Hyperliquid precompiles (0x2222…, 0x3333…), so no
campaign was run; properties documented only (reduced mode).

## STEP 5: MANUAL REVIEW AREAS

- Privacy: none.
- Front-running: users can queue withdrawals ahead of oracle-reported slashing (M-2).
- Cryptography: only ERC20Permit (OZ).
- DeFi / oracle: aggregation averages oracles with staleness filtering and a sanity checker; reporting blocked for
  inactive validators or pending rebalance (M-4). L1 operations are fire-and-forget (L-2).

## FINDINGS

| ID | Severity | Title | Location |
|---|---|---|---|
| H-1 | High | Exchange ratio mixes 18-decimal stake with 8-decimal rewards/slashing | StakingAccountant.sol:197-220 |
| M-1 | Medium | Exchange ratio subtraction can underflow and brick stake/withdraw | StakingAccountant.sol:214-216 |
| M-2 | Medium | Queued withdrawals escape slashing reported during the delay | StakingManager.sol:256-296, 378-407 |
| M-3 | Medium | Deactivating the delegated validator blocks staking and withdrawals | ValidatorManager.sol:155-169, 463-468 |
| M-4 | Medium | Rewards/slashing not reportable for inactive or rebalancing validators | ValidatorManager.sol:304-310, 409-433 |
| M-5 | Medium | cancelWithdrawal does not restore buffer/L1 op; redelegation via SpotDeposit only | StakingManager.sol:919-957 |
| L-1 | Low | processValidatorRedelegation checks EVM balance for L1 funds | StakingManager.sol:362-369 |
| L-2 | Low | L1 operations marked processed without confirmation; ordering; queue reset | StakingManager.sol:627-757 |
| L-3 | Low | withdrawalDelay applies retroactively, not bound to L1 delay | StakingManager.sol:378-383, 814-817 |
| L-4 | Low | Whitelist removal locks a staker's exit | StakingManager.sol:256-261 |
| I-1 | Info | Unchecked kHYPE transfer return values | StakingManager.sol:277, 402, 935 |
| I-2 | Info | 1e10 divisibility, dead remainder code, SENTINEL_ROLE never granted | StakingManager.sol |
| I-3 | Info | Initializers not disabled; KHYPE approve race | KHYPE.sol and others |

Full descriptions: `findings.json`.

## ACTION PLAN

- High: normalise units in the exchange ratio and staking limit (H-1).
- Medium: guard the ratio against underflow; recompute payouts at confirmation; let users exit when the delegated
  validator is inactive; allow slashing reports for any validator; fix cancellation accounting.
- Low: reconcile L1 operations, store unlock time per request, apply whitelist to deposits only.

## WORKFLOW CHECKLIST

- [x] Step 1: Slither scan, triaged
- [x] Step 2: Upgradeability and ERC20 checks
- [x] Step 3: Printers generated and reviewed (text, no PNG)
- [~] Step 4: Properties documented; no fuzzing (Echidna not available)
- [x] Step 5: Manual review done
