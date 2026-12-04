# Security audit report: Kinetiq (kHYPE liquid staking)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark snapshot, scope.txt)
- **Chain:** HyperEVM
- **Auditor:** gebug (gebug-brainstorm + gebug-work), focused mode `audit-only`
- **Bounty platform:** Code4rena

## Executive summary

- Scope: 9 files, 2664 lines.
- **Raw findings produced by vuln-hunter**: 0 Critical + 1 High + 3 Medium + 4 Low + 0 Info.
- **Findings surviving skeptical-triager (Phase 6.5)**: 8 (4 Medium+ AFFIRM; Low skip 6.5).
- **Findings surviving PoC severity recalibration (Phase 8)**: n/a, `audit-only` mode (poc_status NOT_BUILT, severity capped at HIGH pending PoC).
- **Findings recommended for bounty submission (K3)**: 0 by the strict K3 rule (requires a PASSING PoC); all Medium+ recommended for PoC.
- No headline exploit: no PoC was built in `audit-only` mode, so `exploit/` is empty.

Coverage: code-walked StakingManager, StakingAccountant, ValidatorManager, OracleManager, KHYPE, PauserRegistry, DefaultOracle, DefaultAdapter, IOracleAdapter. PARTIAL: no fuzzing and no PoCs, so every finding is a HYPOTHESIS with poc_status NOT_BUILT. L1Write precompile behavior (lib, out of scope) was taken from its interface only.

Attack-vector docs loaded: `lst-lrt.md`, `restaking.md`, `oracle-integration.md`.

## Findings summary

| # | Severity | Title | Contract | PoC status |
|---|---|---|---|---|
| 1 | High | Exchange ratio mixes 8-decimal rewards/slashing with 18-decimal staked HYPE | src/StakingAccountant.sol | NOT_BUILT |
| 2 | Medium | Withdrawal amount is fixed at queue time, letting users snipe rewards and dodge slashing | src/StakingManager.sol | NOT_BUILT |
| 3 | Medium | Slashing cannot be reported for a deactivated validator | src/ValidatorManager.sol | NOT_BUILT |
| 4 | Medium | Deactivating the delegated validator blocks all staking and withdrawal queueing | src/ValidatorManager.sol | NOT_BUILT |
| 5 | Low | stake requires msg.value divisible by 1e10, making the remainder-to-buffer branch dead code | src/StakingManager.sol | NOT_BUILT |
| 6 | Low | Rebalance redelegation checks EVM balance for HYPE that never left L1 | src/StakingManager.sol | NOT_BUILT |
| 7 | Low | Deauthorizing a paused contract in PauserRegistry leaves it permanently paused | src/PauserRegistry.sol | NOT_BUILT |
| 8 | Low | Removing a kHYPE token from the accountant changes the exchange ratio for everyone | src/StakingAccountant.sol | NOT_BUILT |

## Detailed findings

### 1. [HIGH] Exchange ratio mixes 8-decimal rewards/slashing with 18-decimal staked HYPE

- **Contract:** src/StakingAccountant.sol
- **Function:** _getExchangeRatio
- **Line:** L197-220
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

ValidatorManager documents totalRewards and totalSlashing as 8-decimal L1 amounts (ValidatorManager.sol L54, L57), while StakingAccountant.totalStaked/totalClaimed are recorded from msg.value and hypeAmount in 18-decimal wei (StakingManager.sol L249, L307). _getExchangeRatio computes totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount (L216) without scaling, so rewards and slashing are understated by 1e10. kHYPE holders effectively never receive rewards and slashing is never socialized, mispricing every stake and withdrawal. The same mix appears in the stakingLimit check (StakingManager.sol L234-L236). Fix: scale rewards and slashing by 1e10 (or track everything in one unit).

### 2. [MEDIUM] Withdrawal amount is fixed at queue time, letting users snipe rewards and dodge slashing

- **Contract:** src/StakingManager.sol
- **Function:** queueWithdrawal / _processConfirmation
- **Line:** L256-296
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

queueWithdrawal converts kHYPE to HYPE at the current ratio (L274) and stores a fixed hypeAmount (L280-L285); _processConfirmation pays that amount after withdrawalDelay (L382-L406) regardless of slashing reported in between. Rewards arrive as discrete jumps through OracleManager.generatePerformance -> reportRewardEvent (OracleManager.sol L272-L275, at most once per 24h per validator). An attacker stakes right before a reward report and queues a withdrawal right after, capturing a share of rewards earned over the whole period for one block of exposure (cost: 0.1% unstake fee). Conversely, users who see a pending slash can queue first and exit at the pre-slash rate, pushing the full loss onto remaining holders. Fix: settle at min(rate at queue, rate at confirm) and smooth reward accrual.

### 3. [MEDIUM] Slashing cannot be reported for a deactivated validator

- **Contract:** src/ValidatorManager.sol
- **Function:** updateValidatorPerformance / reportSlashingEvent
- **Line:** L304-345, 427-438
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

updateValidatorPerformance, reportRewardEvent and reportSlashingEvent all carry validatorActive(validator) (L311, L412, L430). The natural response to a misbehaving validator is deactivateValidator (L155-L169), after which OracleManager.generatePerformance reverts in updateValidatorPerformance (OracleManager.sol L262), so a slash that happened before or after deactivation is never written to totalSlashing. The exchange ratio stays inflated, early withdrawers exit at the unslashed price and the loss lands on the last holders. generatePerformance is also blocked while the validator has a pending rebalance (OracleManager.sol L151). Fix: allow slashing reports for inactive validators.

### 4. [MEDIUM] Deactivating the delegated validator blocks all staking and withdrawal queueing

- **Contract:** src/ValidatorManager.sol
- **Function:** getDelegation
- **Line:** L463-468
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

getDelegation reverts when the delegated validator is inactive (L466). StakingManager.stake (via _distributeStake, StakingManager.sol L436) and queueWithdrawal (L291-L292) both call it, so after deactivateValidator every stake and every withdrawal request reverts until a manager calls setDelegation to another active validator. Users cannot exit during exactly the incident that triggered deactivation, even when the hypeBuffer holds enough HYPE to pay them. Fix: let queueWithdrawal fall back to the buffer or to the inactive validator for undelegation.

### 5. [LOW] stake requires msg.value divisible by 1e10, making the remainder-to-buffer branch dead code

- **Contract:** src/StakingManager.sol
- **Function:** _distributeStake
- **Line:** L439-472
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

For UserDeposit, _distributeStake requires amount % 1e10 == 0 (L441) before any buffering, so ordinary deposits with sub-1e10 wei precision revert, including those sent to receive() (L208-L211). The later remainder handling (L461-L472) can never execute for the original amount. Fix: drop the require and rely on the remainder-to-buffer path.

### 6. [LOW] Rebalance redelegation checks EVM balance for HYPE that never left L1

- **Contract:** src/StakingManager.sol
- **Function:** processValidatorRedelegation
- **Line:** L362-368
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

RebalanceWithdrawal only undelegates on L1 (L534-L545, L693) and never brings HYPE to the EVM, but processValidatorRedelegation requires address(this).balance >= amount (L365). The check is satisfied only by unrelated HYPE (buffer or pending user claims), so closeRebalanceRequests (ValidatorManager.sol L281-L283) reverts when the EVM side is low, leaving validators stuck with a pending rebalance (which also blocks generatePerformance). Fix: remove the EVM balance requirement for RebalanceDeposit.

### 7. [LOW] Deauthorizing a paused contract in PauserRegistry leaves it permanently paused

- **Contract:** src/PauserRegistry.sol
- **Function:** deauthorizeContract / unpauseContract
- **Line:** L100-106, 141-146
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

unpauseContract requires the target to be authorized (L101). deauthorizeContract does not clear isPaused (L141-L146), so a contract that is deauthorized while paused stays paused until it is re-authorized; any contract reading isPaused (KHYPE transfers, StakingManager) is frozen in the meantime. Fix: clear isPaused on deauthorization or allow unpausing unauthorized entries.

### 8. [LOW] Removing a kHYPE token from the accountant changes the exchange ratio for everyone

- **Contract:** src/StakingAccountant.sol
- **Function:** deauthorizeStakingManager
- **Line:** L99-124
- **poc_status:** NOT_BUILT (HYPOTHESIS; cheapest falsifier: local Foundry test of the cited path)

deauthorizeStakingManager removes the token from _uniqueTokens when no other manager uses it (L119-L121), but totalStaked/totalClaimed keep that manager's HYPE. Its kHYPE supply drops out of the denominator in _getExchangeRatio (L203-L206), so the ratio jumps up for remaining tokens and the deauthorized manager's users are no longer accounted for.

## Fuzzing summary

Not run in this benchmark run (reduced mode, see run.md). Invariants that would be asserted: kHYPEToHYPE(totalSupply) == totalStaked + rewards - claimed - slashing in one unit; hypeBuffer <= address(this).balance; totalQueuedWithdrawals == sum of open requests.

## Methodology

- Static analysis: Slither (in-scope build; unused-return on kHYPE transfer/transferFrom (KHYPE is OZ ERC20 and reverts, rejected), reentrancy hits on L1Write precompile calls (trusted system address, rejected)). Aderyn not installed.
- Manual: vuln-hunter checklist and attack-vector docs applied inline per subsystem.
- Skeptical-triager checks applied to Medium+ candidates (Defense Inventory incomplete, so Check 3 passes with note).
- PoC: not built (the skill requires mainnet-fork PoCs and no RPC was available).

## Honest negative notes

- processL1Operations() no-arg overload has no modifier but calls the role-gated public overload internally, so msg.sender is still checked (code-path falsifier, StakingManager.sol L627, L760).
- First-depositor inflation: exchange ratio uses recorded totalStaked, not balances, so donations do not move it (StakingAccountant.sol L216).
- Oracle values are averaged across trusted adapters with MIN_VALID_ORACLES; oracle operators are trusted roles (bounty scope).

## Cite verification

All file:line citations were checked against the source in `src/`.
