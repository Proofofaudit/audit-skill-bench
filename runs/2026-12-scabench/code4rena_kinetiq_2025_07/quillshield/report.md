# QuillShield audit: Kinetiq (code4rena_kinetiq_2025_07)

Skill: quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis (BSA) with the layer plugins it references (semantic guard, state invariant, reentrancy, oracle, proxy/upgrade, input/arithmetic, external call, signature/replay, DoS/griefing). BSA finding format, tiered depth (PoC sketch only for Critical/High).

Scope: src/KHYPE.sol, src/OracleManager.sol, src/PauserRegistry.sol, src/StakingAccountant.sol, src/StakingManager.sol, src/ValidatorManager.sol, src/oracles/DefaultAdapter.sol, src/oracles/DefaultOracle.sol, src/oracles/IOracleAdapter.sol.

## Phase 1: Behavioral decomposition

```
Contract: StakingManager
Type: DeFi (liquid staking)
States: totalStaked, totalClaimed, totalQueuedWithdrawals, hypeBuffer, _withdrawalRequests, _pendingDeposits/_pendingWithdrawals, _cancelledWithdrawalAmount
Key Invariants:
  - kHYPE minted/burned at accountant exchange rate
  - user receives hypeAmount locked at queue time after withdrawalDelay
  - every queued L1 operation is processed exactly once
  - pause flags gate the matching user flows
Privileged Roles: DEFAULT_ADMIN, MANAGER, OPERATOR, TREASURY, SENTINEL, ValidatorManager
Value Entry/Exit: stake/receive, confirmWithdrawal, batchConfirmWithdrawals, L1 precompiles
Engines: ETE, ACTE, SITE (full)

Contract: StakingAccountant
Type: DeFi (accounting)
Key Invariants: ratio = (staked + rewards - claimed - slashing) / Σ kHYPE supply; units consistent
Engines: ETE, ACTE, SITE

Contract: ValidatorManager / OracleManager / DefaultOracle / DefaultAdapter
Type: Governance-like (oracle + validator registry)
Key Invariants: rewards/slashing reported once, in the same units as stake; pending rebalances closed with matching funds
Engines: ETE lite, ACTE, SITE

Contract: KHYPE / PauserRegistry
Type: Token / Utility
Engines: KHYPE ETE, ACTE lite, SITE lite; PauserRegistry ACTE lite, SITE lite
```

## Phase 2-4: Findings

### [F-1] Rewards and slashing in 8 decimals are added to 18-decimal HYPE in the exchange rate
Severity: High  |  Confidence: 49%
Location: src/ValidatorManager.sol#L54-L57 (totalSlashing/totalRewards "In 8 decimals"); src/StakingAccountant.sol#L197-L219, _getExchangeRatio(); src/StakingManager.sol#L230-L237, stake()
Root Cause: `totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount` mixes wei-denominated `totalStaked`/`totalClaimed` with 8-decimal reward/slashing totals. The same mix is used for the staking-limit check.
Exploit:
1. Oracle reports 100 HYPE of rewards as 100e8.
2. Exchange rate rises by 100e8 wei (1e-8 HYPE) instead of 100e18.
3. Stakers never receive rewards in the ratio, and slashing is ignored; if instead reporters use 18 decimals, every other 8-decimal consumer (L1 ops) is off by 1e10.
Impact: kHYPE holders lose all staking yield and slashing is not socialized, or the ratio is off by 1e10 depending on oracle units.
Fix: Normalize rewards/slashing to 18 decimals (`* 1e10`) before use, and document a single unit.
PoC:
```solidity
function test_rewardUnits() public {
    stakingManager.stake{value: 100 ether}();
    vm.prank(oracleManager); validatorManager.reportRewardEvent(v, 10e8); // 10 HYPE in 8 dec
    assertApproxEqAbs(accountant.kHYPEToHYPE(100 ether), 100 ether, 1e9); // ~no reward reflected
}
```

### [F-2] Withdrawal amount locked at queue time lets users front-run slashing and back-run rewards
Severity: High  |  Confidence: 34%
Location: src/StakingManager.sol#L256-L296, queueWithdrawal(); src/StakingManager.sol#L378-L407, _processConfirmation(); src/OracleManager.sol#L142-L286, generatePerformance()
Root Cause: `hypeAmount = kHYPEToHYPE(postFeeKHYPE)` is fixed when the request is queued, while kHYPE is only burned at confirmation. Rewards/slashing are pushed in discrete jumps by `generatePerformance` (at most once per 24h per validator).
Exploit:
1. Observe a pending `generatePerformance` tx that reports slashing (or see on-L1 slashing before the 24h report).
2. Queue withdrawal of all kHYPE at the pre-slash rate.
3. After the delay, confirm and receive the pre-slash HYPE; remaining holders absorb the whole loss. Symmetrically, stake just before a reward report and queue right after to capture the jump.
Impact: Slashing losses shifted onto remaining stakers; rewards siphoned by just-in-time stakers (fee of 0.1% is the only cost).
Fix: Compute payout as `min(rate at queue, rate at confirm)`, or apply slashing to queued withdrawals; report rewards continuously.

### [F-3] confirmWithdrawal ignores the withdrawalPaused flag
Severity: Medium  |  Confidence: 34%
Location: src/StakingManager.sol#L302-L331, confirmWithdrawal() / batchConfirmWithdrawals()
Root Cause: Semantic guard inconsistency: `queueWithdrawal` is gated by `whenWithdrawalNotPaused`; the two functions that actually move HYPE out are not.
Pattern Evidence: queueWithdrawal checks withdrawalPaused ✓; confirmWithdrawal ✗; batchConfirmWithdrawals ✗ (guard frequency 1/3 of withdrawal-path functions, but the missing ones are the value-exit points).
Exploit:
1. Manager pauses withdrawals during an incident.
2. Users with matured requests still drain HYPE via confirmWithdrawal.
Impact: The withdrawal pause does not stop outflows.
Fix: Add `whenWithdrawalNotPaused` to both confirm functions.

### [F-4] Deactivating the delegated validator blocks staking and withdrawal queueing; its slashing can no longer be reported
Severity: Medium  |  Confidence: 34%
Location: src/ValidatorManager.sol#L155-L167, deactivateValidator(); L463-L467, getDelegation(); L409-L436, reportRewardEvent()/reportSlashingEvent(); L304-L311, updateValidatorPerformance()
Root Cause: `getDelegation` reverts when the delegated validator is inactive, and `deactivateValidator` does not move the delegation. Reward/slashing reports require `validatorActive`.
Exploit:
1. Manager deactivates a misbehaving delegated validator.
2. `stake()` and `queueWithdrawal()` revert until a new delegation is set.
3. Slashing accrued on the deactivated validator cannot be reported; the exchange rate stays inflated and early withdrawers exit at the inflated rate.
Impact: DoS of user flows and unaccounted slashing loss.
Fix: Require or auto-switch delegation on deactivation; allow reports for inactive validators that still hold stake.

### [F-5] Rebalance redelegation checks the EVM balance for funds that stay on L1
Severity: Medium  |  Confidence: 24%
Location: src/ValidatorManager.sol#L250-L284, closeRebalanceRequests(); src/StakingManager.sol#L362-L368, processValidatorRedelegation(); L495-L501, _distributeStake()
Root Cause: RebalanceWithdrawal only undelegates on L1 (no `sendCWithdrawal`), so funds stay in the L1 staking balance. `processValidatorRedelegation` nevertheless requires `address(this).balance >= amount`, which is the EVM balance holding user buffer and pending claims.
Exploit:
1. Rebalance larger than the EVM balance: `closeRebalanceRequests` reverts; validators stay with pending rebalance, blocking `generatePerformance` and `reactivateValidator`.
2. If the EVM balance is large enough, the check passes against unrelated user funds, giving false assurance.
Impact: Rebalance flow DoS and blocked performance/reward reporting for affected validators.
Fix: Remove the EVM balance check for RebalanceDeposit, or track L1 staking balance separately.

### [F-6] cancelWithdrawal leaves the queued L1 withdrawal and the consumed buffer in place
Severity: Medium  |  Confidence: 24%
Location: src/StakingManager.sol#L919-L957, cancelWithdrawal() / redelegateWithdrawnHYPE()
Root Cause: Queueing removed `hypeAmount` from `hypeBuffer` and/or queued an L1 UserWithdrawal. Cancelling returns kHYPE but neither restores the buffer nor removes the pending L1 op. `redelegateWithdrawnHYPE` then requires the full amount on the EVM and sends it as a SpotDeposit, which calls `sendCDeposit` from spot even if the HYPE is on the EVM.
Impact: Buffer accounting drifts below real holdings; redelegation can revert or double-count; HYPE may sit idle.
Fix: On cancel, credit back the buffer portion and track the L1 portion separately; redelegate the actual source.

### [F-7] Deauthorizing a staking manager removes its kHYPE supply from the exchange rate
Severity: Medium  |  Confidence: 20%
Location: src/StakingAccountant.sol#L99-L123, deauthorizeStakingManager(); L197-L219, _getExchangeRatio()
Root Cause: The token is removed from `_uniqueTokens` while `totalStaked`/`totalClaimed` keep the manager's history, so outstanding supply disappears from the denominator.
Impact: Exchange rate jumps for remaining tokens; holders of the remaining kHYPE redeem more than their share.
Fix: Block deauthorization while the token has supply, or subtract the manager's net stake.

### [F-8] Exchange-rate subtraction can underflow and brick stake/withdraw
Severity: Low  |  Confidence: 20%
Location: src/StakingAccountant.sol#L216, _getExchangeRatio()
Root Cause: `totalStaked + rewards - totalClaimed - slashing` reverts if slashing exceeds net stake; all conversions revert.

### [F-9] Stakes not divisible by 1e10 always revert
Severity: Low  |  Confidence: 20%
Location: src/StakingManager.sol#L219-L252 (stake), L441 (_distributeStake)
Root Cause: `require(amount % 1e10 == 0)` runs before the buffer logic, so the later remainder handling is dead code and `receive()` deposits of arbitrary amounts fail.

### [F-10] resetL1OperationsQueue silently drops pending deposits/withdrawals
Severity: Low  |  Confidence: 15%
Location: src/StakingManager.sol#L963-L973, resetL1OperationsQueue()
Root Cause: Pending L1 ops are deleted with no reconciliation; HYPE already sent to L1 stays undelegated and user withdrawals are not undelegated.

### [F-11] Deauthorized contracts in PauserRegistry can never be unpaused
Severity: Low  |  Confidence: 15%
Location: src/PauserRegistry.sol#L100-L146, unpauseContract() / deauthorizeContract()
Root Cause: `unpauseContract` requires the contract to be authorized; deauthorizing a paused contract leaves `isPaused = true` permanently.

### [F-12] Missing bounds on admin parameters
Severity: Low  |  Confidence: 12%
Location: src/StakingManager.sol#L814-L817 setWithdrawalDelay(), L773 setTargetBuffer(); src/OracleManager.sol#L290-L317 setMaxPerformanceBound() (OPERATOR role), setMinValidOracles()
Root Cause: No upper bounds; withdrawal delay can lock funds indefinitely; MIN_VALID_ORACLES above the oracle count bricks reporting.

### [F-13] Oracle decreases are ignored and a single oracle is sufficient
Severity: Low  |  Confidence: 12%
Location: src/OracleManager.sol#L223-L282, generatePerformance()
Root Cause: Averages that go down vs. stored totals are silently dropped; with MIN_VALID_ORACLES = 1, one compromised or buggy active oracle sets rewards for the whole protocol.

### [F-14] withdrawFromSpot lacks the pause check used by other value-moving operator functions
Severity: Low  |  Confidence: 10%
Location: src/StakingManager.sol#L994-L997, withdrawFromSpot()

## Engine coverage summary

| Contract | ETE | ACTE | SITE | Notes |
|---|---|---|---|---|
| StakingManager | F-2, F-9 | F-3, F-14 | F-5, F-6, F-10 | reentrancy: nonReentrant on all value exits, CEI ok |
| StakingAccountant | F-1, F-7 | ok | F-8 | no donation attack (ratio from accounting) |
| ValidatorManager | F-1 | ok | F-4, F-5 | |
| OracleManager / oracles | F-13 | F-12 | ok | |
| KHYPE | ok | ok | ok | permit via OZ EIP-712 (signature layer ok) |
| PauserRegistry | N/A | ok | F-11 | |
