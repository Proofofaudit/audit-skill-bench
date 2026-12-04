# sc-auditor security report: code4rena_kinetiq_2025_07

Skill: sc-auditor (Archethect) `/security-auditor`, commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8. Mode: default workflow, autonomous gates (MAP confirmed, HUNT selection 'all'), serial fallback (no Agent tool), Slither only, no Solodit, no checklist.

Scope: 9 files, rootDir `/projects/sandbox/calibration/scabench/code4rena_kinetiq_2025_07/src`.

| Section | Count |
|---|---|
| 1. Proved Findings | 4 |
| 2. Confirmed (Unproven) | 4 |
| 3. Detected Candidates | 2 |
| 4. Design Tradeoffs | 1 |
| 5. Discarded | 2 |

## 1. Proved Findings

### [HIGH] KH-001: receive() restakes every native HYPE transfer, including HYPE returned from L1 for withdrawals

- Location: `src/StakingManager.sol` lines 208-211, `receive`
- Category: state_machine_gap; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (1) -> VERIFY sustained (1) -> verified

`receive()` calls `stake()` for every native transfer. HYPE that the protocol moves back from HyperCore spot to the EVM (`withdrawFromSpot`, which sends to the HYPE system address and credits this contract) arrives as a native transfer, so it is treated as a new user deposit: kHYPE is minted to the sender (the L1 system address) and the HYPE beyond the buffer target is sent straight back to L1 and re-delegated. The HYPE needed to pay queued withdrawals never stays on the EVM side, so `confirmWithdrawal` reverts with 'Insufficient contract balance'. If the incoming amount violates stake limits (min/max stake, not divisible by 1e10, whitelist, paused), the transfer reverts instead. Either way, withdrawals cannot be paid from L1 proceeds and the kHYPE supply is inflated with unbacked shares owned by the system address.

**Impact:** User withdrawals beyond the EVM buffer cannot be confirmed; kHYPE supply inflated, diluting the exchange rate for all holders.

**Exploit sketch:**

1. stake 1 HYPE
2. queueWithdrawal(1 kHYPE)
3. L1 returns 0.999 HYPE to StakingManager via native transfer
4. receive() -> stake(): kHYPE minted to 0x2222..., HYPE forwarded to L1
5. confirmWithdrawal reverts

Numeric example: 0.999 HYPE returned -> 0.999 kHYPE minted to 0x2222.., contract balance 0, claim of 0.999 HYPE reverts

**Proof:** Foundry PoC `test_exploit_KH001_receiveRestakesL1Withdrawals` PASS (models the L1 return as a native transfer from 0x2222...; HyperCore crediting semantics are assumed, not executed).

**Remediation:** Make receive() accept funds without staking when msg.sender is the HYPE system address (or any non-user source), and keep stake() explicit.

### [MEDIUM] KH-002: Withdrawal amount is fixed at queue time, so stakers can capture reward steps and escape slashing reports

- Location: `src/StakingManager.sol` lines 256-296, `queueWithdrawal`
- Category: economic_differential; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (0) -> VERIFY sustained (0) -> verified

The kHYPE/HYPE ratio only changes when `OracleManager.generatePerformance` pushes cumulative reward or slashing deltas into `ValidatorManager`. `queueWithdrawal` converts kHYPE to HYPE at the current ratio and stores that fixed `hypeAmount`. A staker can deposit right before a reward report and queue a withdrawal right after it, collecting a full reporting period of rewards for one block of exposure (only the 0.1% unstake fee is paid). In the other direction, a holder who sees a slashing report coming can queue a withdrawal first and keep the pre-slash amount; because the locked kHYPE stays in total supply and the slashed HYPE is subtracted from the pool, the remaining holders absorb the withdrawer's share of the loss.

**Impact:** Dilution of long-term stakers' rewards and transfer of slashing losses to remaining holders.

**Exploit sketch:**

1. stake(1 HYPE)
2. oracle reports 0.2 HYPE reward on 2 HYPE TVL
3. queueWithdrawal(1 kHYPE) -> hypeAmount ~1.099 HYPE

Numeric example: 1 HYPE in, ~1.099 HYPE locked out one block later (PoC)

**Proof:** Foundry PoCs `test_exploit_KH002_rewardStepCapture` and `test_exploit_KH002_slashEscape` PASS.

**Remediation:** Settle withdrawals at min(queue-time, confirm-time) ratio, and accrue rewards continuously or require a minimum holding time.

### [MEDIUM] KH-003: Slashing and rewards of a deactivated validator can no longer be reported, and deactivating the delegated validator halts staking and withdrawals

- Location: `src/ValidatorManager.sol` lines 409-438, `reportSlashingEvent`
- Category: oracle; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (1) -> VERIFY sustained (0) -> verified

`reportRewardEvent`, `reportSlashingEvent` and `updateValidatorPerformance` require the validator to be active. A validator is typically deactivated because it performs badly, but `deactivateValidator` leaves the delegated stake in place. From that moment `OracleManager.generatePerformance` reverts for it, so any slashing it suffers is never subtracted in `StakingAccountant._getExchangeRatio`: kHYPE stays overpriced, withdrawers exit at the inflated ratio and the shortfall falls on the remaining holders. In addition, `getDelegation` reverts when the delegated validator is inactive, so `stake()` and `queueWithdrawal()` revert until a manager sets a new delegation.

**Impact:** Unaccounted slashing (exchange rate overstated) and a staking/withdrawal outage after a deactivation.

**Exploit sketch:**

1. deactivateValidator(v)
2. L1 slash on v
3. reportSlashingEvent reverts 'Validator not active'
4. holders withdraw at the old ratio

Numeric example: 0.5 HYPE slash on 2 HYPE TVL never recorded -> ratio stays 1.0 instead of 0.75

**Proof:** Foundry PoC `test_exploit_KH003_inactiveValidatorSlashUnreportable` PASS.

**Remediation:** Allow reward/slash reporting for any existing validator; decouple getDelegation's active check from withdrawals.

### [MEDIUM] KH-005: closeRebalanceRequests reverts unless the EVM balance covers funds that stay delegated on L1

- Location: `src/StakingManager.sol` lines 362-368, `processValidatorRedelegation`
- Category: dos; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (0) -> VERIFY sustained (0) -> verified

A rebalance withdrawal only undelegates stake on L1 (the funds stay in the staking balance); the later redelegation just queues a delegate operation. `processValidatorRedelegation` nevertheless requires `address(this).balance >= amount`, the EVM balance, which holds only the buffer and claimable withdrawals. Closing a rebalance larger than the EVM balance reverts, the validator stays flagged with a pending rebalance, and `OracleManager.generatePerformance` refuses to report rewards or slashing for it while it is pending.

**Impact:** Rebalances cannot be closed; reward/slashing reporting for the validator is blocked meanwhile.

**Exploit sketch:**

1. rebalanceWithdrawal(v, 5 HYPE)
2. closeRebalanceRequests(v) reverts

Numeric example: 5 HYPE rebalance with 0 EVM balance -> revert

**Proof:** Foundry PoC `test_exploit_KH005_closeRebalanceNeedsEvmBalance` PASS.

**Remediation:** Drop the EVM balance check for RebalanceDeposit.

## 2. Confirmed (Unproven)

### [MEDIUM] KH-004: cancelWithdrawal does not restore hypeBuffer and redelegateWithdrawnHYPE re-deposits from spot HYPE that is actually on the EVM

- Location: `src/StakingManager.sol` lines 919-957, `cancelWithdrawal`
- Category: economic_differential; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-2) -> judge_confirmed

When a withdrawal is queued, `_withdrawFromValidator` first takes the amount out of `hypeBuffer` and queues only the rest as an L1 undelegation + cWithdrawal. `cancelWithdrawal` returns the kHYPE and records the full `hypeAmount` in `_cancelledWithdrawalAmount`, but it does not restore `hypeBuffer` and does not remove the already queued L1 withdrawal. `redelegateWithdrawnHYPE` then requires the amount on the EVM balance yet calls `_distributeStake(SpotDeposit)`, which only issues `sendCDeposit` from the spot balance and queues a delegation. The EVM HYPE is never moved, the buffer is permanently understated, and the cDeposit consumes spot HYPE that belongs to other users' pending withdrawals (or fails on L1).

**Impact:** Accounting drift between hypeBuffer, spot and staking balances; pending withdrawals of other users can become unfunded.

**Exploit sketch:**

1. queueWithdrawal served from buffer
2. cancelWithdrawal
3. redelegateWithdrawnHYPE

Numeric example: buffer 10 -> 9 after a 1 HYPE request; cancel + redelegate leaves buffer 9 while EVM holds 10

**Proof:** Not proven: the etched L1Write only emits events, so spot/staking balances cannot be observed in Foundry.

**Remediation:** Track the buffer/L1 split per request and reverse exactly that on cancel; redelegate EVM funds via the UserDeposit path.

### [LOW] KH-006: User withdrawals always undelegate from the current delegation, not from where the stake sits

- Location: `src/StakingManager.sol` lines 289-293, `queueWithdrawal`
- Category: state_machine_gap; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> judge_confirmed

`queueWithdrawal` always queues the L1 undelegation against the current delegation target. Once the delegation is switched, the new validator may hold less than the requested amount; the L1 undelegation then fails on HyperCore (asynchronously, without reverting on EVM) and the user's withdrawal is unfunded until operators intervene.

**Proof:** Not proven: L1 state not modelled.

### [LOW] KH-008: Staking limit uses global rewards of all managers and ignores slashing

- Location: `src/StakingManager.sol` lines 230-236, `stake`
- Category: economic_differential; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-2) -> judge_confirmed

The staking-limit check adds the global `validatorManager.totalRewards()` (all staking managers) to this manager's `totalStaked` and ignores `totalSlashing`. With several managers the limit is reached too early; after slashing it is reached too late.

### [LOW] KH-010: PauserRegistry.deauthorizeContract on a paused contract leaves it paused forever

- Location: `src/PauserRegistry.sol` lines 141-146, `deauthorizeContract`
- Category: state_machine_gap; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

`deauthorizeContract` removes a contract from the authorized set without clearing `isPaused`. If it was paused, `unpauseContract` now reverts and the contract stays paused until it is re-authorized.

## 3. Detected Candidates

### [LOW] KH-007: OracleManager averages cumulative reward/slash counters over a changing oracle set

- Location: `src/OracleManager.sol` lines 226-279, `generatePerformance`
- Category: oracle; confidence: Possible; proof: none; status: candidate
- DA chain: ATTACK degraded (-3) -> VERIFY degraded (-3) -> candidate

`generatePerformance` averages cumulative `accRewardAmount` and `accSlashAmount` over the oracles that happen to be active, fresh and in bounds in that call. When the set changes (an oracle goes stale, is deactivated, or a new oracle with a lower cumulative value is added), the average can drop below the stored cumulative value; because only positive deltas are applied, slashing that happens in the meantime is not reported, and a later recovery of the average can report rewards twice.

**Proof:** Not attempted (needs multiple oracle adapters).

### [INFORMATIONAL] KH-009: Small withdrawals pay no unstake fee and round the L1 undelegation up

- Location: `src/StakingManager.sol` lines 266-271, `queueWithdrawal`
- Category: arithmetic; confidence: Possible; proof: none; status: candidate
- DA chain: ATTACK degraded (-3) -> VERIFY degraded (-3) -> candidate

The unstake fee rounds down, so requests under 1000 wei pay no fee, and each non-buffer withdrawal rounds its L1 amount up to the next 1e10 wei.

## 4. Design Tradeoffs

### [LOW] KH-011: resetL1OperationsQueue discards queued user undelegations

- Location: `src/StakingManager.sol` lines 963-974, `resetL1OperationsQueue`
- Category: design_tradeoff; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

The emergency reset deletes all pending L1 operations, including the user undelegations that fund queued withdrawals; operators must re-queue them manually or those withdrawals stay unfunded.

## 5. Discarded

### [INFORMATIONAL] KH-012: Slither unchecked-transfer on kHYPE.transfer/transferFrom

- Location: `src/StakingManager.sol` lines 277-277, `queueWithdrawal`
- Category: token; confidence: Possible; proof: none; status: discarded
- DA chain: ATTACK invalidated (-6) -> VERIFY invalidated (-6) -> discarded

kHYPE transfers return true or revert.

**Dismissal (DA chain):** Invalidated. / Invalidated.

### [INFORMATIONAL] KH-013: Slither reentrancy-no-eth in StakingManager / OracleManager

- Location: `src/StakingManager.sol` lines 627-666, `processL1Operations`
- Category: reentrancy; confidence: Possible; proof: none; status: discarded
- DA chain: ATTACK invalidated (-6) -> VERIFY invalidated (-6) -> discarded

Calls target kHYPE, the accountant, validator manager and the L1Write precompile.

**Dismissal (DA chain):** Invalidated. / Invalidated.

## Static Analysis Summary

Slither (in-scope): high 3, medium 33, low 37, informational 31. Aderyn: not installed.

- unchecked-transfer: 3 (false positive / no impact on review)
- reentrancy-no-eth: 6 (false positive / no impact on review)
- uninitialized-local: 9 (false positive / no impact on review)
- unused-return: 18 (false positive / no impact on review)
- calls-loop/timestamp/low-level/naming: 68 (false positive / no impact on review)

## System Map Summary

- **StakingManager** (`src/StakingManager.sol`): HYPE liquid staking entry point on HyperEVM: stake() mints kHYPE, queues L1 delegation via L1Write precompile, keeps an EVM buffer, handles 7-day queued withdrawals, rebalancing hooks and admin rescue.
- **StakingAccountant** (`src/StakingAccountant.sol`): Global exchange ratio: (totalStaked + totalRewards - totalClaimed - totalSlashing) / sum(kHYPE supplies).
- **ValidatorManager** (`src/ValidatorManager.sol`): Validator registry, delegation target per staking manager, rebalance requests, cumulative rewards/slashing counters fed by OracleManager.
- **OracleManager** (`src/OracleManager.sol`): Aggregates oracle adapters (average of fresh, in-bound reports) and pushes performance, reward and slashing deltas to ValidatorManager once per MIN_UPDATE_INTERVAL.
- **KHYPE** (`src/KHYPE.sol`): Pausable ERC20Permit share token; mint/burn by StakingManager.
- **PauserRegistry** (`src/PauserRegistry.sol`): Per-contract pause flags for authorized contracts.
- **DefaultOracle / OracleAdapter** (`src/oracles/DefaultOracle.sol`): Operator-fed validator metrics incl. cumulative reward and slashing, exposed through the adapter.

Key invariants:

- INV-001: kHYPE value = (staked + rewards - claimed - slashing) / supply and every holder shares rewards and losses pro rata over time
- INV-002: Queued withdrawals can be confirmed after the delay (EVM balance >= owed HYPE once L1 funds return)
- INV-003: hypeBuffer equals HYPE held on EVM for instant withdrawals
- INV-004: Every slashing or reward on a validator holding protocol stake is reflected in totalSlashing/totalRewards
- INV-005: Staking, withdrawals and rebalancing remain live
