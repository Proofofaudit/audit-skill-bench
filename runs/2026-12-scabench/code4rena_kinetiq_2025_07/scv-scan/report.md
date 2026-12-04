# scv-scan report: code4rena_kinetiq_2025_07

Scope: files in `scope.txt` (9 files, 2664 lines). Workflow: SKILL.md phases 1-4 (cheatsheet, grep pass A, semantic pass B, deep validation against reference files, report).

### Transaction-Ordering Dependence: withdrawal value locked at queue time lets users front-run slashing reports

**File:** `src/StakingManager.sol` L256-L292
**Severity:** Medium

**Description:** `queueWithdrawal` converts kHYPE to a fixed `hypeAmount` using the current exchange ratio, and `confirmWithdrawal` later pays exactly that amount. Slashing only reaches the ratio when an operator calls `OracleManager.generatePerformance`, which is a public mempool transaction. A holder who sees a slashing report pending (or observes the slash on L1) can queue a withdrawal first and exit at the pre-slash rate, pushing the whole loss onto the remaining stakers.

**Code:**
```solidity
uint256 hypeAmount = stakingAccountant.kHYPEToHYPE(postFeeKHYPE);
kHYPE.transferFrom(msg.sender, address(this), kHYPEAmount);
_withdrawalRequests[msg.sender][withdrawalId] = WithdrawalRequest({
    hypeAmount: hypeAmount, ...
```

**Recommendation:** Price withdrawals at confirmation time (or take the minimum of the queue-time and confirm-time rate), so losses reported during the withdrawal delay also apply to queued withdrawals.

### Requirement Violation: cancelled withdrawals break buffer and spot accounting

**File:** `src/StakingManager.sol` L919-L953
**Severity:** Medium

**Description:** `queueWithdrawal` may satisfy a request partly or fully from `hypeBuffer` (decreasing it) and queues an L1 withdrawal for the rest. `cancelWithdrawal` neither restores `hypeBuffer` nor removes the queued L1 withdrawal, and adds the full `hypeAmount` to `_cancelledWithdrawalAmount`. `redelegateWithdrawnHYPE` then requires that amount as EVM balance but uses `SpotDeposit`, which only calls `sendCDeposit` from L1 spot without sending the EVM HYPE. Buffer HYPE can thus be counted twice or left stranded in the contract, and the buffer target is silently lost.

**Code:**
```solidity
delete _withdrawalRequests[user][withdrawalId];
totalQueuedWithdrawals -= hypeAmount;
kHYPE.transfer(user, kHYPEAmount + kHYPEFee);
_cancelledWithdrawalAmount += hypeAmount;
...
_distributeStake(amount, OperationType.SpotDeposit);
```

**Recommendation:** Track how much of each request came from the buffer and restore it on cancel; only redelegate the part that was actually withdrawn from L1, and send it through the same path as user deposits.

### Integer Underflow: exchange ratio reverts when slashing exceeds net stake

**File:** `src/StakingAccountant.sol` L197-L218
**Severity:** Low

**Description:** `totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount` reverts with a checked underflow once accumulated slashing plus claims exceed stake plus rewards. Every `stake` and `queueWithdrawal` calls this ratio, so a large slashing event makes both functions revert (DoS on critical paths, overflow-underflow heuristic 6).

**Code:**
```solidity
uint256 totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount;
return Math.mulDiv(totalHYPE, 1e18, totalKHYPESupply);
```

**Recommendation:** Floor the result at zero (or cap slashing) and handle a zero ratio explicitly.

### Requirement Violation: stakes not divisible by 1e10 revert; remainder handling is dead code

**File:** `src/StakingManager.sol` L434-L462
**Severity:** Low

**Description:** `_distributeStake` requires `amount % 1e10 == 0` for user deposits, so any `stake()` whose `msg.value` has non-zero low 10 digits reverts, although `minStakeAmount` and the later `remainder` branch suggest arbitrary amounts are expected. The remainder branch can never run.

**Code:**
```solidity
require(amount % 1e10 == 0, "Amount must be divisible by 1e10");
...
uint256 remainder = amount % 1e10;
if (remainder > 0) { hypeBuffer += remainder; ... }
```

**Recommendation:** Remove the strict requirement and let the existing remainder branch route dust to the buffer, or document and validate the granularity in `stake()`.

### Requirement Violation: staking limit ignores slashing

**File:** `src/StakingManager.sol` L233-L237
**Severity:** Low

**Description:** The staking limit check computes `netStaked = totalStaked + rewardsAmount - totalClaimed` without subtracting `totalSlashing`, unlike the exchange ratio. After a slash the protocol accepts less new stake than the configured limit allows.

**Code:**
```solidity
uint256 netStaked = totalStaked + rewardsAmount - totalClaimed;
require(netStaked + msg.value <= stakingLimit, "Staking limit reached");
```

**Recommendation:** Subtract `validatorManager.totalSlashing()` so the limit uses the same net figure as the exchange ratio.

## Discarded candidates

- `processL1Operations()` overload without a modifier: it calls the `onlyRole(OPERATOR_ROLE)` overload internally, so the role check still applies to `msg.sender`.
- `.call{value}` in `confirmWithdrawal`/`batchConfirmWithdrawals`: `nonReentrant`, state deleted before the call (reentrancy false positive).
- Unbounded `_pendingWithdrawals`/`_pendingDeposits` loops: operator-only and batchable via `batchSize` (dos-gas-limit false positive).
- `uint64(...)` downcasts: preceded by `require(... <= type(uint64).max)`.
- `unchecked { ++i; }` loop counters: bounded loops.
- `kHYPE.transfer` without return check: kHYPE is the protocol's own OpenZeppelin token.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 2     |
| Low      | 3     |
| Info     | 0     |
