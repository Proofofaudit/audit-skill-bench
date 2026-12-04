# Smart Contract Security Audit Report (auditmos skills)

**Project:** Kinetiq kHYPE liquid staking (code4rena 2025-07)
**Files Analyzed:** src/KHYPE.sol, src/OracleManager.sol, src/PauserRegistry.sol, src/StakingAccountant.sol, src/StakingManager.sol, src/ValidatorManager.sol, src/oracles/DefaultAdapter.sol, src/oracles/DefaultOracle.sol, src/oracles/IOracleAdapter.sol
**Skills applied:** audit-staking, audit-state-validation, audit-math-precision, audit-oracle, audit-reentrancy, audit-signature
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 9 | Low: 3

---

## [HIGH] 1. Withdrawal amount is fixed at queue time, so stakers escape slashing reported during the delay
**Skill:** audit-staking  
**Pattern:** #5 (Update not applied to pending state)  
**File:** `src/StakingManager.sol`  
**Lines:** 256-296  
**Function:** `queueWithdrawal()`

### Description
queueWithdrawal converts kHYPE to HYPE with the current exchange ratio and stores hypeAmount. The kHYPE stays in supply until confirmation, but the payout no longer moves with the ratio. When a slashing event is reported during the 7-day delay, the loss is spread over the remaining holders while queued withdrawers are paid the pre-slash amount. Anyone watching validator performance (or the oracle tx in the mempool) can queue first.

### Vulnerable Code
```solidity
256:     function queueWithdrawal(uint256 kHYPEAmount) external nonReentrant whenNotPaused whenWithdrawalNotPaused {
257:         // Check whitelist if enabled
258:         if (whitelistEnabled) {
259:             require(isWhitelisted(msg.sender), "Address not whitelisted");
260:         }
261: 
262:         require(kHYPEAmount > 0, "Invalid amount");
263:         require(kHYPE.balanceOf(msg.sender) >= kHYPEAmount, "Insufficient kHYPE balance");
264: 
265:         uint256 withdrawalId = nextWithdrawalId[msg.sender];
266: 
267:         // Calculate fee in kHYPE using mulDiv for precision
268:         // kHYPEAmount is in 8 decimals
269:         uint256 kHYPEFee = msg.sender == treasury ? 0 : Math.mulDiv(kHYPEAmount, unstakeFeeRate, BASIS_POINTS);
270:         uint256 postFeeKHYPE = kHYPEAmount - kHYPEFee;
271: 
272:         // Convert post-fee kHYPE to HYPE using StakingAccountant
273:         // Both kHYPE and HYPE are in 8 decimals
274:         uint256 hypeAmount = stakingAccountant.kHYPEToHYPE(postFeeKHYPE);
275: 
276:         // Lock kHYPE tokens
277:         kHYPE.transferFrom(msg.sender, address(this), kHYPEAmount);
278: 
279:         // Create withdrawal request
280:         _withdrawalRequests[msg.sender][withdrawalId] = WithdrawalRequest({
281:             hypeAmount: hypeAmount,
282:             kHYPEAmount: postFeeKHYPE,
283:             kHYPEFee: kHYPEFee,
284:             timestamp: block.timestamp
285:         });
286: 
287:         nextWithdrawalId[msg.sender]++;
288:         totalQueuedWithdrawals += hypeAmount;
289: 
290:         // Withdraw from current delegation
291:         address currentDelegation = validatorManager.getDelegation(address(this));
292:         require(currentDelegation != address(0), "No delegation set");
293:         _withdrawFromValidator(currentDelegation, hypeAmount, OperationType.UserWithdrawal);
294: 
295:         emit WithdrawalQueued(address(this), msg.sender, withdrawalId, kHYPEAmount, hypeAmount, kHYPEFee);
```

### Impact
Attack Vector: Direct, any kHYPE holder. Slashing losses are shifted onto stakers who did not exit; the shortfall grows with queued volume.

### Proof of Concept
```solidity
kHYPE.approve(sm, bal); sm.queueWithdrawal(bal); // hypeAmount = 100
oracleManager.generatePerformance(v); // reports 10% slash
vm.warp(+7 days); sm.confirmWithdrawal(0); // receives 100, others absorb the loss
```

### Remediation
Store the kHYPE amount and compute HYPE at confirmation as min(queued value, current value), or apply slashing to pending requests.

---

## [MEDIUM] 2. Rewards are recognised in one 24h step, letting stakers buy in just before the update
**Skill:** audit-staking  
**Pattern:** #4 (Flash Deposit/Withdraw Griefing)  
**File:** `src/OracleManager.sol`  
**Lines:** 262-282  
**Function:** `generatePerformance() / StakingAccountant._getExchangeRatio()`

### Description
Accrued rewards enter totalRewards only when generatePerformance runs (at most once per MIN_UPDATE_INTERVAL). The exchange ratio jumps at that moment. A staker who stakes right before the update and queues a withdrawal right after captures a day's rewards for one block of exposure, paying only the 0.1% unstake fee.

### Vulnerable Code
```solidity
262:         validatorManager.updateValidatorPerformance(
263:             validator,
264:             avgBalance,
265:             avgUptimeScore,
266:             avgSpeedScore,
267:             avgIntegrityScore,
268:             avgSelfStakeScore
269:         );
270: 
271:         // Report only new rewards/slashing
272:         if (avgRewardAmount > previousRewards) {
273:             uint256 newRewardAmount = avgRewardAmount - previousRewards;
274:             validatorManager.reportRewardEvent(validator, newRewardAmount);
275:         }
276:         if (avgSlashAmount > previousSlashing) {
277:             uint256 newSlashAmount = avgSlashAmount - previousSlashing;
278:             validatorManager.reportSlashingEvent(validator, newSlashAmount);
279:         }
280: 
281:         // Update lastUpdateTime for this validator at the end of successful execution
282:         lastValidatorUpdate[validator] = block.timestamp;
```

### Impact
Reward dilution for long-term stakers whenever the daily reward exceeds the unstake fee.

### Proof of Concept
```solidity
sm.stake{value: X}(); // block before update
oracleManager.generatePerformance(v);
sm.queueWithdrawal(kHYPE.balanceOf(me)); // hypeAmount includes the reward step
```

### Remediation
Stream rewards over the interval or apply the ratio at confirmation time.

---

## [MEDIUM] 3. Slashing and rewards cannot be reported for a deactivated validator
**Skill:** audit-state-validation  
**Pattern:** #8 (State transition blocks critical ops)  
**File:** `src/ValidatorManager.sol`  
**Lines:** 409-436  
**Function:** `reportRewardEvent / reportSlashingEvent / updateValidatorPerformance`

### Description
All three oracle entry points carry validatorActive. Deactivating a validator (for example because it misbehaved) stops any later slashing from reaching totalSlashing, while the stake may still be delegated to it until rebalanced. generatePerformance reverts for such validators.

### Vulnerable Code
```solidity
409:     function reportRewardEvent(
410:         address validator,
411:         uint256 amount
412:     ) external onlyRole(ORACLE_MANAGER_ROLE) validatorActive(validator) {
413:         require(amount > 0, "Invalid reward amount");
414: 
415:         // Update reward amounts
416:         totalRewards += amount;
417:         validatorRewards[validator] += amount;
418: 
419:         emit RewardEventReported(validator, amount);
420:     }
421: 
422:     /* ========== SLASHING ========== */
423: 
424:     /// @notice Report a slashing event for a validator
425:     /// @param validator Address of the validator to be slashed
426:     /// @param amount Amount to slash from the validator
427:     function reportSlashingEvent(
428:         address validator,
429:         uint256 amount
430:     ) external onlyRole(ORACLE_MANAGER_ROLE) validatorActive(validator) {
431:         require(amount > 0, "Invalid slash amount");
432: 
433:         // Update slashing amounts
434:         totalSlashing += amount;
435:         validatorSlashing[validator] += amount;
436: 
```

### Impact
Exchange ratio overstates backing after a slashing on a deactivated validator; withdrawers drain the shortfall from remaining stakers.

### Proof of Concept
```solidity
vm.prank(manager); vm.deactivateValidator(v);
vm.prank(oracleMgr); vm.expectRevert('Validator not active'); vm.reportSlashingEvent(v, 1e18);
```

### Remediation
Use validatorExists for reward/slash reporting.

---

## [MEDIUM] 4. Deactivating the delegated validator blocks all staking and withdrawal requests
**Skill:** audit-state-validation  
**Pattern:** #8 (Improper Pause/state gating)  
**File:** `src/ValidatorManager.sol`  
**Lines:** 155-167  
**Function:** `deactivateValidator / getDelegation`

### Description
getDelegation requires the delegated validator to be active. After deactivateValidator, stake() (through _distributeStake) and queueWithdrawal both call getDelegation and revert until a manager calls setDelegation.

### Vulnerable Code
```solidity
155:     function deactivateValidator(address validator) external whenNotPaused nonReentrant validatorExists(validator) {
156:         // limit the msg.sender to MANAGER_ROLE
157:         require(hasRole(MANAGER_ROLE, msg.sender), "Not authorized");
158: 
159:         (bool exists, uint256 index) = _validatorIndexes.tryGet(validator);
160:         require(exists, "Validator does not exist");
161: 
162:         Validator storage validatorData = _validators[index];
163:         require(validatorData.active, "Validator already inactive");
164: 
165:         // Update state after withdrawal request
166:         validatorData.active = false;
167: 
```

### Impact
Temporary DoS of deposits and exit requests; users cannot exit while the validator is being dealt with.

### Proof of Concept
```solidity
vm.deactivateValidator(currentDelegation); vm.expectRevert('Delegated validator not active'); sm.queueWithdrawal(1e18);
```

### Remediation
Update delegation atomically on deactivation, or let withdrawals fall back to any validator holding stake.

---

## [MEDIUM] 5. User withdrawals always undelegate from the current delegation, not where stake sits
**Skill:** audit-state-validation  
**Pattern:** #5 (Wrong ID/target)  
**File:** `src/StakingManager.sol`  
**Lines:** 291-293  
**Function:** `queueWithdrawal()`

### Description
queueWithdrawal queues the L1 undelegation against validatorManager.getDelegation(this). After a delegation change, the new validator may hold far less than requested. HyperCore L1 actions fail silently, so the request is recorded while no HYPE is actually freed.

### Vulnerable Code
```solidity
291:         address currentDelegation = validatorManager.getDelegation(address(this));
292:         require(currentDelegation != address(0), "No delegation set");
293:         _withdrawFromValidator(currentDelegation, hypeAmount, OperationType.UserWithdrawal);
```

### Impact
Confirmations later fail with 'Insufficient contract balance' or are paid from the buffer belonging to other users.

### Proof of Concept
```solidity
setDelegation(sm, v2) with v2 stake 0; queueWithdrawal(large); processL1Operations(); // undelegate on v2 fails on L1, user claim unbacked
```

### Remediation
Track stake per validator and split withdrawals across validators with stake.

---

## [MEDIUM] 6. Rebalance redelegation and cancelled-withdrawal redelegation check the EVM balance but never move EVM HYPE
**Skill:** audit-math-precision  
**Pattern:** #5 (Mismatched accounting)  
**File:** `src/StakingManager.sol`  
**Lines:** 485-501  
**Function:** `_distributeStake (SpotDeposit/RebalanceDeposit), processValidatorRedelegation, redelegateWithdrawnHYPE`

### Description
processValidatorRedelegation and redelegateWithdrawnHYPE require address(this).balance >= amount, but the RebalanceDeposit and SpotDeposit branches never send EVM HYPE to L1 (only UserDeposit does). Rebalance withdrawals only undelegate on L1, so the funds are on HyperCore staking, not in the EVM contract. The check either reverts closeRebalanceRequests or passes using the buffer and user claim liquidity. cancelWithdrawal also adds the full hypeAmount to _cancelledWithdrawalAmount even when the request was served from the buffer or its L1 withdrawal was already queued.

### Vulnerable Code
```solidity
485:         } else if (operationType == OperationType.SpotDeposit) {
486:             // For spot deposits, first move from spot balance to staking balance
487:             uint256 truncatedAmount = _convertTo8Decimals(amount, false);
488:             require(truncatedAmount <= type(uint64).max, "Amount exceeds uint64 max");
489: 
490:             // 1. First move from spot balance to staking balance using cDeposit
491:             l1Write.sendCDeposit(uint64(truncatedAmount));
492: 
493:             // 2. Queue the delegation operation (8 decimals)
494:             _queueL1Operation(validator, truncatedAmount, OperationType.RebalanceDeposit);
495:         } else if (operationType == OperationType.RebalanceDeposit) {
496:             // For rebalance deposits, just queue the operation
497:             // Convert to 8 decimals
498:             uint256 truncatedAmount = _convertTo8Decimals(amount, false);
499: 
500:             // Queue the delegation operation (8 decimals)
501:             _queueL1Operation(validator, truncatedAmount, operationType);
```

### Impact
Rebalances stuck, or redelegation accounting double-counts HYPE that is reserved for user claims.

### Proof of Concept
```solidity
vm.rebalanceWithdrawal(sm, [v], [100e18]); // EVM balance 0
vm.expectRevert('Insufficient balance'); vm.closeRebalanceRequests(sm, [v]);
```

### Remediation
Check and move the correct balance for each operation type; track cancelled amounts by where the funds are.

---

## [MEDIUM] 7. Exchange ratio reverts when slashing plus claims exceed staked plus rewards
**Skill:** audit-math-precision  
**Pattern:** #2 (Edge-case arithmetic)  
**File:** `src/StakingAccountant.sol`  
**Lines:** 197-219  
**Function:** `_getExchangeRatio()`

### Description
totalHYPE = totalStaked + rewards - totalClaimed - slashing underflows and reverts if a large slash is reported. Every stake, queueWithdrawal and preview then reverts.

### Vulnerable Code
```solidity
197:     function _getExchangeRatio() internal view returns (uint256) {
198:         // Calculate total kHYPE supply across all unique tokens
199:         uint256 totalKHYPESupply = 0;
200:         uint256 uniqueTokenCount = _uniqueTokens.length();
201: 
202:         // Sum up the supply of each unique token
203:         for (uint256 i = 0; i < uniqueTokenCount; i++) {
204:             address tokenAddress = _uniqueTokens.at(i);
205:             totalKHYPESupply += IERC20(tokenAddress).totalSupply();
206:         }
207: 
208:         // Return 1:1 ratio when no kHYPE has been minted yet
209:         if (totalKHYPESupply == 0) {
210:             return 1e18; // 1:1 ratio with 18 decimals precision
211:         }
212: 
213:         // Calculate total HYPE (in 8 decimals)
214:         uint256 rewardsAmount = validatorManager.totalRewards();
215:         uint256 slashingAmount = validatorManager.totalSlashing();
216:         uint256 totalHYPE = totalStaked + rewardsAmount - totalClaimed - slashingAmount;
217: 
218:         // Calculate ratio with 18 decimals precision
219:         return Math.mulDiv(totalHYPE, 1e18, totalKHYPESupply);
```

### Impact
Protocol-wide DoS after a severe slashing event; users cannot exit.

### Proof of Concept
```solidity
stake 100, report slash 101 -> kHYPEToHYPE reverts (panic 0x11)
```

### Remediation
Floor totalHYPE at zero and handle the insolvent case explicitly.

---

## [MEDIUM] 8. HYPE sent to StakingManager.receive() is staked and mints kHYPE to the sender
**Skill:** audit-state-validation  
**Pattern:** #3 (Unexpected inputs)  
**File:** `src/StakingManager.sol`  
**Lines:** 208-211  
**Function:** `receive()`

### Description
receive() calls stake(). HYPE that returns to the contract from HyperCore (withdrawFromSpot / sendCWithdrawal) or any operational transfer is treated as a new user stake: it mints kHYPE to the sending system address and is re-routed through the buffer/L1 instead of funding confirmWithdrawal. With the whitelist enabled, amounts not divisible by 1e10, or below minStakeAmount, the transfer reverts.

### Vulnerable Code
```solidity
208:     receive() external payable {
209:         // Simply call the stake function
210:         stake();
211:     }
```

### Impact
Withdrawn HYPE can be locked or turned into unbacked claims, starving user withdrawals.

### Proof of Concept
```solidity
vm.deal(SYSTEM, 1e18); vm.prank(SYSTEM); (bool ok,) = address(sm).call{value:1e18}(''); // mints kHYPE to SYSTEM
```

### Remediation
Accept plain HYPE from the system/L1 addresses without staking; keep stake() explicit.

---

## [MEDIUM] 9. Pausing StakingManager blocks withdrawal confirmations
**Skill:** audit-state-validation  
**Pattern:** #8 (Improper Pause Mechanism)  
**File:** `src/StakingManager.sol`  
**Lines:** 302-331  
**Function:** `confirmWithdrawal / batchConfirmWithdrawals`

### Description
Matured withdrawals carry whenNotPaused; kHYPE transfers also stop when kHYPE is paused. Users whose 7-day delay has passed cannot claim during a pause.

### Vulnerable Code
```solidity
302:     function confirmWithdrawal(uint256 withdrawalId) external nonReentrant whenNotPaused {
303:         uint256 amount = _processConfirmation(msg.sender, withdrawalId);
304:         require(amount > 0, "No valid withdrawal request");
305:         require(address(this).balance >= amount, "Insufficient contract balance");
306: 
307:         stakingAccountant.recordClaim(amount);
308: 
309:         // Process withdrawal using call instead of transfer
310:         (bool success, ) = payable(msg.sender).call{value: amount}("");
311:         require(success, "Transfer failed");
312:     }
313: 
314:     function batchConfirmWithdrawals(uint256[] calldata withdrawalIds) external nonReentrant whenNotPaused {
315:         uint256 totalAmount = 0;
316: 
317:         for (uint256 i = 0; i < withdrawalIds.length; i++) {
318:             totalAmount += _processConfirmation(msg.sender, withdrawalIds[i]);
319:         }
320: 
321:         // Process total withdrawal if any valid requests were found
322:         if (totalAmount > 0) {
323:             require(address(this).balance >= totalAmount, "Insufficient contract balance");
324: 
325:             stakingAccountant.recordClaim(totalAmount);
326: 
327:             // Process withdrawal using call instead of transfer
328:             (bool success, ) = payable(msg.sender).call{value: totalAmount}("");
329:             require(success, "Transfer failed");
330:         }
331:     }
```

### Impact
Funds of exiting users are frozen for the pause duration.

### Proof of Concept
```solidity
pauser.pauseContract(sm); vm.expectRevert('Contract is paused'); sm.confirmWithdrawal(0);
```

### Remediation
Allow confirmations while paused or use a dedicated pause flag.

---

## [MEDIUM] 10. Deauthorizing a paused contract in PauserRegistry leaves it paused forever
**Skill:** audit-state-validation  
**Pattern:** #1 (Unchecked multi-step state)  
**File:** `src/PauserRegistry.sol`  
**Lines:** 100-145  
**Function:** `deauthorizeContract / unpauseContract`

### Description
deauthorizeContract removes the address but keeps isPaused[address] = true. unpauseContract requires the contract to be authorized, so the contract stays paused until it is re-authorized.

### Vulnerable Code
```solidity
100:     function unpauseContract(address contractAddress) external onlyRole(UNPAUSER_ROLE) {
101:         require(_authorizedContracts.contains(contractAddress), "Contract not authorized");
102:         require(isPaused[contractAddress], "Contract not paused");
103: 
104:         isPaused[contractAddress] = false;
105:         emit ContractUnpaused(contractAddress);
106:     }
107: 
108:     /**
109:      * @notice Emergency function to pause all authorized contracts
110:      */
111:     function emergencyPauseAll() external onlyRole(PAUSE_ALL_ROLE) {
112:         uint256 length = _authorizedContracts.length();
113: 
114:         for (uint256 i = 0; i < length; i++) {
115:             address contractAddress = _authorizedContracts.at(i);
116:             if (!isPaused[contractAddress]) {
117:                 isPaused[contractAddress] = true;
118:                 emit ContractPaused(contractAddress);
119:             }
120:         }
121:     }
122: 
123:     /* ========== AUTHORIZATION FUNCTIONS ========== */
124: 
125:     /**
126:      * @notice Authorizes a contract to be pausable
127:      * @param contractAddress Address of the contract to authorize
128:      */
129:     function authorizeContract(address contractAddress) external onlyRole(DEFAULT_ADMIN_ROLE) {
130:         require(contractAddress != address(0), "Invalid contract address");
131:         require(!_authorizedContracts.contains(contractAddress), "Contract already authorized");
132: 
133:         _authorizedContracts.add(contractAddress);
134:         emit ContractAuthorized(contractAddress);
135:     }
136: 
137:     /**
138:      * @notice Removes authorization from a contract
139:      * @param contractAddress Address of the contract to deauthorize
```

### Impact
Admin mistake cascades to users: all whenNotPaused functions of that contract are frozen.

### Proof of Concept
```solidity
pauseContract(sm); deauthorizeContract(sm); vm.expectRevert('Contract not authorized'); unpauseContract(sm);
```

### Remediation
Clear isPaused on deauthorization or allow unpausing unauthorized addresses.

---

## [LOW] 11. User deposits must be multiples of 1e10 and the remainder branch is dead code
**Skill:** audit-math-precision  
**Pattern:** #2 (Rounding)  
**File:** `src/StakingManager.sol`  
**Lines:** 439-472  
**Function:** `_distributeStake()`

### Description
UserDeposit requires amount % 1e10 == 0 before buffering, so the later remainder handling never runs and any stake with dust reverts, including HYPE arriving through receive().

### Vulnerable Code
```solidity
439:         if (operationType == OperationType.UserDeposit) {
440:             // Check that amount can be cleanly divided into 8 decimals
441:             require(amount % 1e10 == 0, "Amount must be divisible by 1e10");
442: 
443:             // Handle buffer first
444:             uint256 currentBuffer = hypeBuffer;
445:             uint256 target = targetBuffer;
446:             if (amount > 0 && currentBuffer < target) {
447:                 uint256 bufferSpace = target - currentBuffer;
448:                 uint256 amountToBuffer = Math.min(amount, bufferSpace);
449:                 hypeBuffer = currentBuffer + amountToBuffer;
450:                 amount -= amountToBuffer;
451: 
452:                 emit BufferIncreased(amountToBuffer, hypeBuffer);
453:             }
454: 
455:             // If no amount left after buffer, return
456:             if (amount == 0) {
457:                 return;
458:             }
459: 
460:             // Ensure amount after buffer is still divisible by 1e10
461:             uint256 remainder = amount % 1e10;
462:             if (remainder > 0) {
463:                 // Add the remainder to the buffer
464:                 hypeBuffer += remainder;
465:                 amount -= remainder;
466:                 /// @dev It will retain those decimals in this contract, providing exit liquidity.
467: 
468:                 // If all amount went to buffer, return
469:                 if (amount == 0) {
470:                     return;
471:                 }
472:             }
```

### Impact
Usability DoS for non-rounded amounts.

### Proof of Concept
```solidity
sm.stake{value: 1e18 + 1}(); // reverts 'Amount must be divisible by 1e10'
```

### Remediation
Drop the early require and keep the remainder-to-buffer logic, or refund dust.

---

## [LOW] 12. Unstake fee rounds down to zero for small withdrawals
**Skill:** audit-math-precision  
**Pattern:** #7 (Rounding Leaks Value From Protocol)  
**File:** `src/StakingManager.sol`  
**Lines:** 269-274  
**Function:** `queueWithdrawal()`

### Description
kHYPEFee = kHYPEAmount * unstakeFeeRate / 10000 rounds down; amounts below 1000 wei pay no fee.

### Vulnerable Code
```solidity
269:         uint256 kHYPEFee = msg.sender == treasury ? 0 : Math.mulDiv(kHYPEAmount, unstakeFeeRate, BASIS_POINTS);
270:         uint256 postFeeKHYPE = kHYPEAmount - kHYPEFee;
271: 
272:         // Convert post-fee kHYPE to HYPE using StakingAccountant
273:         // Both kHYPE and HYPE are in 8 decimals
274:         uint256 hypeAmount = stakingAccountant.kHYPEToHYPE(postFeeKHYPE);
```

### Impact
Negligible value; fee rounding favours the user.

### Proof of Concept
```solidity
queueWithdrawal(999) -> kHYPEFee 0
```

### Remediation
Use Math.mulDiv(..., Math.Rounding.Ceil).

---

## [LOW] 13. Oracle averages of cumulative rewards/slashing drop when the oracle set changes
**Skill:** audit-oracle  
**Pattern:** #3 (Inconsistent feeds)  
**File:** `src/OracleManager.sol`  
**Lines:** 167-282  
**Function:** `generatePerformance()`

### Description
Cumulative reward and slash values are averaged over whichever oracles are valid in that call. If one oracle goes stale or is removed, the average can fall below the previous recorded value, so new rewards or slashes are ignored until the average catches up.

### Vulnerable Code
```solidity
167:         for (uint256 i = 0; i < oracleCount; ) {
168:             address oracle = authorizedOracles.at(i);
169:             if (!activeOracles[oracle]) {
170:                 unchecked {
171:                     ++i;
172:                 } // Increment before continue
173:                 continue; // Skip inactive oracles
174:             }
175: 
176:             try IOracleAdapter(oracle).getPerformance(validator) returns (
177:                 uint256 balance,
178:                 uint256 uptimeScore,
179:                 uint256 speedScore,
180:                 uint256 integrityScore,
181:                 uint256 selfStakeScore,
182:                 uint256 accRewardAmount,
183:                 uint256 accSlashAmount,
184:                 uint256 timestamp
185:             ) {
186:                 // Check data freshness
187:                 if (block.timestamp > timestamp + MAX_ORACLE_STALENESS) {
188:                     // Skip stale data and continue to next oracle, skip emit event when timestamp is zero
189:                     if (timestamp > 0) emit OracleDataStale(oracle, validator, timestamp, block.timestamp);
190:                     unchecked {
191:                         ++i;
192:                     }
193:                     continue;
194:                 }
195: 
196:                 // Sanity checks
197:                 if (
198:                     uptimeScore <= maxPerformanceBound &&
199:                     speedScore <= maxPerformanceBound &&
200:                     integrityScore <= maxPerformanceBound &&
201:                     selfStakeScore <= maxPerformanceBound
202:                 ) {
203:                     // Aggregate scores
204:                     totalBalance += balance;
205:                     totalUptimeScore += uptimeScore;
206:                     totalSpeedScore += speedScore;
```

### Impact
Delayed or missed slashing/reward recognition; exchange ratio drifts from reality.

### Proof of Concept
```solidity
two oracles report slash 0 and 10; next run only the first is fresh -> avg 0, no slash reported
```

### Remediation
Use per-oracle deltas or require a fixed oracle quorum.

---

## Summary

### Critical / High Issues Requiring Immediate Attention
1. Withdrawal amount is fixed at queue time, so stakers escape slashing reported during the delay (High)

### Checklist verification (always-checklist.md + per-skill checklist.md)
Reentrancy: user entry points are nonReentrant and delete the request before sending HYPE (no finding). Token compatibility: native HYPE and in-house kHYPE only. Access control: privileged functions are role-gated; deactivateValidator checks MANAGER_ROLE inline. Signature: kHYPE uses OZ ERC20Permit (nonce, deadline, chainId, ECDSA), no finding. Oracle: staleness enforced by MAX_ORACLE_STALENESS, bounds by maxPerformanceBound, try/catch around adapters; Chainlink-specific items (sequencer, min/max answer, decimals) not applicable. Staking: separate tokens n/a (exchange-rate LST); donation dilution n/a (accounting uses recorded totals, not balances); flash/step-reward and slashing-escape findings below.
