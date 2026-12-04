# 🔐 Security Review — code4rena_kinetiq_2025_07

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/KHYPE.sol` · `src/OracleManager.sol` · `src/PauserRegistry.sol`<br>`src/StakingAccountant.sol` · `src/StakingManager.sol` · `src/ValidatorManager.sol`<br>`src/oracles/DefaultAdapter.sol` · `src/oracles/DefaultOracle.sol` · `src/oracles/IOracleAdapter.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[80] **1. The exchange ratio adds 8-decimal rewards to 18-decimal stake**

`StakingAccountant._getExchangeRatio` · Confidence: 80

**Description**
The ratio adds `totalRewards` and `totalSlashing` in 8 decimals to `totalStaked` in wei, so stakers get almost no rewards and slashing has almost no effect.

**Fix**

```diff
-        uint256 totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount;
+        uint256 totalHYPE = totalStaked + rewardsAmount * 1e10 - totalClaimed - slashingAmount * 1e10;
```

---

[75] **2. A queued withdrawal keeps its HYPE amount after a slash**

`StakingManager.queueWithdrawal` · Confidence: 75

**Description**
A user who sees a slash report coming queues a withdrawal at the old ratio, so the user keeps the full `hypeAmount` and the other stakers pay the slash.

**Fix**

```diff
-        uint256 amount = _processConfirmation(msg.sender, withdrawalId);
+        // in _processConfirmation: pay min(request.hypeAmount, stakingAccountant.kHYPEToHYPE(request.kHYPEAmount))
+        uint256 amount = _processConfirmation(msg.sender, withdrawalId);
```

---

[75] **3. Slashing of a deactivated validator is never recorded**

`ValidatorManager.reportSlashingEvent` · Confidence: 75

**Description**
After the manager deactivates a validator, `validatorActive` blocks every slash report for it, so the ratio stays too high and withdrawers take HYPE that the slash removed.

**Fix**

```diff
-    ) external onlyRole(ORACLE_MANAGER_ROLE) validatorActive(validator) {
+    ) external onlyRole(ORACLE_MANAGER_ROLE) validatorExists(validator) {
```

---

[70] **4. A stake that is not a multiple of 1e10 wei always reverts**

`StakingManager.stake` · Confidence: 70

**Description**
`_distributeStake` checks `amount % 1e10 == 0` before the buffer step, so any stake with dust reverts and the remainder-to-buffer code never runs.

---

[65] **5. HYPE that returns from L1 goes through stake again**

`StakingManager.receive` · Confidence: 65

**Description**
`receive` calls `stake`, so HYPE that `withdrawFromSpot` sends back mints kHYPE to the sender and goes back to L1, or reverts on the whitelist and minimum checks.

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [80] | The exchange ratio adds 8-decimal rewards to 18-decimal stake |
| 2 | [75] | A queued withdrawal keeps its HYPE amount after a slash |
| 3 | [75] | Slashing of a deactivated validator is never recorded |
| | | **Below Confidence Threshold** |
| 4 | [70] | A stake that is not a multiple of 1e10 wei always reverts |
| 5 | [65] | HYPE that returns from L1 goes through stake again |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **The oracle average of cumulative rewards can drop below the stored total** — `OracleManager.generatePerformance` — Code smells: cumulative `accRewardAmount` and `accSlashAmount` values are averaged over a changing set of active oracles. — When an oracle with a low total joins, new rewards are not reported until the average catches up. Real oracle data is not checked.
- **The ratio subtraction can underflow and stop all stakes and withdrawals** — `StakingAccountant._getExchangeRatio` — Code smells: `totalStaked + rewardsAmount - totalClaimed - slashingAmount` has no floor. — A large slash report makes every `stake` and `queueWithdrawal` revert. The size of slash needed is not computed.
- **A cancelled withdrawal does not restore the buffer it used** — `StakingManager.cancelWithdrawal` — Code smells: the buffer part of the request is added to `_cancelledWithdrawalAmount` and is sent to L1 by `redelegateWithdrawnHYPE`. — The buffer drops below its target and the L1 withdrawal that was queued for the request still runs. The net effect on pending claims is not verified.
- **Rebalance redelegation checks the EVM balance for HYPE that stays on L1** — `StakingManager.processValidatorRedelegation` — Code smells: `address(this).balance >= amount` for funds that a rebalance undelegate keeps in L1 staking. — The close step reverts, or it passes only because the user buffer sits in the contract. The exact L1 flow is not verified.
- **Withdrawals always undelegate from the current delegation target** — `StakingManager.queueWithdrawal` — Code smells: `_withdrawFromValidator(currentDelegation, ...)` ignores where the stake sits after `setDelegation` changes the target. — If the new validator holds less stake than the queued amount, the L1 undelegate fails and the user is not paid. L1 failure behaviour is not verified.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
