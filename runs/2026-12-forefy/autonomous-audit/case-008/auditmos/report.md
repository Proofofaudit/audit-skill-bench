# Auditmos Security Skills Audit: autonomous-audit/case-008

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-slippage`, `audit-staking`, `audit-math-precision`, `audit-state-validation`, `audit-reentrancy`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle (spotPrice is a view, not consumed), signature
**Files Analyzed:** `FeeDistributor.sol`, `LiquidityPool.sol`, `PriceLib.sol`, `interfaces/ILiquidityPool.sol`

> I'm using the **audit-slippage** skill to analyze this contract...
> I'm using the **audit-staking** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...

**Overall:** Critical: 0 | High: 3 | Medium: 4 | Low: 2

---

# Slippage Protection Audit Report

**Contract:** FeeDistributor, LiquidityPool, PriceLib, ILiquidityPool
**Skill:** `audit-slippage`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

## [HIGH] Finding #1: Swaps have no minimum output or deadline, so every swap can be sandwiched
**Pattern:** #1/2 - No Slippage Parameter, No Expiration Deadline
**File:** `LiquidityPool.sol`
**Lines:** 86-112
**Function:** `swapAForB(), swapBForA()`

### Description
swapAForB and swapBForA compute amountOut from current reserves and accept any result. A searcher front-runs a victim's swap to move the price, lets the victim swap at the worse rate, and back-runs to take the difference. Pending transactions can also be executed much later because there is no deadline.

### Vulnerable Code
```solidity
86:     function swapAForB(uint256 amountAIn) external nonReentrant returns (uint256 amountBOut) {
87:         if (amountAIn == 0) revert ZeroAmount();
88:         amountBOut = PriceLib.getAmountOut(amountAIn, reserveA, reserveB, FEE_BPS);
89: 
90:         uint256 feeA = (amountAIn * FEE_BPS) / 10000;
91:         accumulatedFeesA += feeA;
92: 
93:         tokenA.transferFrom(msg.sender, address(this), amountAIn);
94:         reserveA += amountAIn;
95:         reserveB -= amountBOut;
96:         tokenB.transfer(msg.sender, amountBOut);
97:         emit SwapAForB(msg.sender, amountAIn, amountBOut);
98:     }
99: 
100:     function swapBForA(uint256 amountBIn) external nonReentrant returns (uint256 amountAOut) {
101:         if (amountBIn == 0) revert ZeroAmount();
102:         amountAOut = PriceLib.getAmountOut(amountBIn, reserveB, reserveA, FEE_BPS);
103: 
```

### Impact
- **Attack Vector:** MEV sandwich by any searcher
- **Impact Severity:** traders lose up to the whole price impact of their swap

### Proof of Concept
```solidity
// attacker swapAForB(large) -> victim swapAForB(x) gets far less B -> attacker swapBForA(back) with profit
```

### Remediation
Add `uint256 minAmountOut, uint256 deadline` and revert when amountOut < minAmountOut or block.timestamp > deadline.

**Gas Impact:** negligible

## [MEDIUM] Finding #2: addLiquidity/removeLiquidity have no ratio or minimum checks; excess of one token is donated
**Pattern:** #1 - No Slippage Parameter
**File:** `LiquidityPool.sol`
**Lines:** 48-84
**Function:** `addLiquidity(), removeLiquidity()`

### Description
addLiquidity takes both amounts in full and mints min(amountA*supply/reserveA, amountB*supply/reserveB). If the reserve ratio moved (or is front-run), the surplus of one token is gifted to existing LPs. Neither function lets the user set minimum LP or minimum amounts.

### Vulnerable Code
```solidity
48:     function addLiquidity(uint256 amountA, uint256 amountB) external nonReentrant returns (uint256 lpTokens) {
49:         if (amountA == 0 || amountB == 0) revert ZeroAmount();
50:         tokenA.transferFrom(msg.sender, address(this), amountA);
51:         tokenB.transferFrom(msg.sender, address(this), amountB);
52: 
53:         uint256 supply = totalSupply();
54:         if (supply == 0) {
55:             lpTokens = PriceLib.sqrt(amountA * amountB);
56:         } else {
57:             lpTokens = PriceLib.min(
58:                 (amountA * supply) / reserveA,
59:                 (amountB * supply) / reserveB
60:             );
61:         }
62:         if (lpTokens == 0) revert InsufficientLiquidity();
63: 
64:         reserveA += amountA;
65:         reserveB += amountB;
```

### Impact
- **Impact Severity:** LPs lose the surplus token amount to existing LPs or a front-runner

### Proof of Concept
```solidity
// reserves 1:1; attacker swaps to 1:2 before victim addLiquidity(100,100): victim gets LP for 50 of A
```

### Remediation
Compute optimal amounts like Uniswap V2 router and add minLp / minAmount parameters.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | User can specify minTokensOut for all swaps | FAIL | swaps and liquidity functions take no minimum output (#1) |
| 2 | User can specify deadline for time-sensitive operations | FAIL | no deadline parameter (#1) |
| 3 | Slippage calculated correctly (not modified) | N/A |  |
| 4 | Slippage precision matches output token | N/A |  |
| 5 | Hard-coded slippage can be overridden by users | N/A |  |
| 6 | Slippage checked on final output amount | FAIL | no output check at all |
| 7 | Slippage calculated off-chain, not on-chain | N/A |  |
| 8 | Fee tiers not hardcoded (allow multiple options) | N/A |  |
| 9 | Proper deadline validation (not block.timestamp) | FAIL | no deadline |

---

# Staking & Reward Security Audit Report

**Contract:** FeeDistributor, LiquidityPool, PriceLib, ILiquidityPool
**Skill:** `audit-staking`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 2 | Low: 0

## [HIGH] Finding #3: FeeDistributor pays fees on current LP balance with no reward debt, so LP tokens can be moved between addresses to claim the same fees repeatedly
**Pattern:** #6/4 - Balance Caching Issues, Flash deposit
**File:** `FeeDistributor.sol`
**Lines:** 52-62
**Function:** `claimFees()`

### Description
pending = lpBalance * accFeesPerLp / 1e18 - lastSnapshot[user]. A new address has snapshot 0, so it is credited the full historical accumulator for whatever LP it holds now. An attacker claims, transfers the LP tokens to a fresh address, claims again, and repeats, draining all deposited fees. A flash-borrowed or just-minted LP position also collects all historical fees.

### Vulnerable Code
```solidity
52:     function claimFees() external nonReentrant {
53:         uint256 lpBalance = lpToken.balanceOf(msg.sender);
54:         uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender];
55:         uint256 pendingB = (lpBalance * accFeesPerLpB) / PRECISION - lastSnapshotB[msg.sender];
56:         if (pendingA == 0 && pendingB == 0) revert NothingToClaim();
57:         lastSnapshotA[msg.sender] = (lpBalance * accFeesPerLpA) / PRECISION;
58:         lastSnapshotB[msg.sender] = (lpBalance * accFeesPerLpB) / PRECISION;
59:         if (pendingA > 0) tokenA.transfer(msg.sender, pendingA);
60:         if (pendingB > 0) tokenB.transfer(msg.sender, pendingB);
61:         emit FeesClaimed(msg.sender, pendingA, pendingB);
62:     }
```

### Impact
- **Attack Vector:** Direct, any LP holder
- **Impact Severity:** theft of all fees in FeeDistributor

### Proof of Concept
```solidity
fd.claimFees(); lp.transfer(alt1, bal); vm.prank(alt1); fd.claimFees(); // claims again
// repeat with alt2, alt3 ... until distributor is empty
```

### Remediation
Track staked LP inside the distributor (stake/unstake) with rewardDebt updated on every balance change, or hook LP transfers to checkpoint both parties.

**Gas Impact:** negligible

## [MEDIUM] Finding #4: Fees sent by LiquidityPool.distributeFees are never added to accFeesPerLp and stay stuck
**Pattern:** #5 - Update Not Called After Reward Distribution
**File:** `LiquidityPool.sol`
**Lines:** 114-123
**Function:** `distributeFees()`

### Description
distributeFees transfers tokens straight to feeDistributor. Only FeeDistributor.depositFees (which pulls tokens with transferFrom) updates the accumulators, so pool fees arriving by plain transfer are never claimable. depositFees also silently ignores amounts when lpSupply == 0.

### Vulnerable Code
```solidity
114:     function distributeFees() external nonReentrant {
115:         require(feeDistributor != address(0), "no distributor");
116:         uint256 feesA = accumulatedFeesA;
117:         uint256 feesB = accumulatedFeesB;
118:         accumulatedFeesA = 0;
119:         accumulatedFeesB = 0;
120:         if (feesA > 0) tokenA.transfer(feeDistributor, feesA);
121:         if (feesB > 0) tokenB.transfer(feeDistributor, feesB);
122:         emit FeesDistributed(feeDistributor, feesA, feesB);
123:     }
```

### Impact
- **Impact:** swap fees lost for LPs, locked in FeeDistributor with no sweep

### Proof of Concept
```solidity
pool.distributeFees(); assertEq(fd.accFeesPerLpA(), 0); // tokens sit in fd forever
```

### Remediation
Have the pool approve and call depositFees, or add a notify function that accounts for balance increases.

**Gas Impact:** negligible

## [MEDIUM] Finding #5: claimFees underflows and reverts after an LP's balance decreases
**Pattern:** #6 - Balance Caching Issues
**File:** `FeeDistributor.sol`
**Lines:** 54-58,66-67
**Function:** `claimFees(), pendingFees()`

### Description
lastSnapshot stores lpBalance * acc at the last claim. If the user later holds fewer LP tokens (partial removeLiquidity or transfer), lpBalance * acc can be below the snapshot and the subtraction reverts, so the user cannot claim fees earned afterwards until the accumulator grows past the old value.

### Vulnerable Code
```solidity
54:         uint256 pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[msg.sender];
55:         uint256 pendingB = (lpBalance * accFeesPerLpB) / PRECISION - lastSnapshotB[msg.sender];
56:         if (pendingA == 0 && pendingB == 0) revert NothingToClaim();
57:         lastSnapshotA[msg.sender] = (lpBalance * accFeesPerLpA) / PRECISION;
58:         lastSnapshotB[msg.sender] = (lpBalance * accFeesPerLpB) / PRECISION;
// ...
66:         pendingA = (lpBalance * accFeesPerLpA) / PRECISION - lastSnapshotA[staker];
67:         pendingB = (lpBalance * accFeesPerLpB) / PRECISION - lastSnapshotB[staker];
```

### Impact
- **Impact:** fee claims DoS for users who reduce their position

### Proof of Concept
```solidity
fd.claimFees(); pool.removeLiquidity(bal/2); fd.depositFees(small, small);
vm.expectRevert(); fd.claimFees();
```

### Remediation
Use per-user rewardDebt updated on balance changes (see above).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **Separate tokens:** Reward token cannot be same as staking token (prevents first depositor attack) | PASS | fee tokens differ from LP token |
| 2 | **No direct transfer dilution:** totalSupply tracks staked amounts, not token balance | PASS | acc index uses lpToken.totalSupply, not a balance |
| 3 | **Precision protection:** Minimum stake enforced or sufficient scaling to prevent rounding to zero | FAIL | acc index truncates small deposits (#8) |
| 4 | **Flash protection:** Time locks, minimum duration, or anti-sandwich mechanisms implemented | FAIL | rewards keyed to current LP balance, no stake/lock (#3) |
| 5 | **Index updates:** updateReward called before AND after reward distribution | FAIL | pool's distributeFees does not update the index (#4) |
| 6 | **Balance integrity:** Cached balances updated correctly during claims | FAIL | snapshot not updated on LP transfers (#3, #5) |

---

# Mathematical Precision Audit Report

**Contract:** FeeDistributor, LiquidityPool, PriceLib, ILiquidityPool
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 2

## [LOW] Finding #6: accFeesPerLp truncation loses small fee deposits
**Pattern:** #2 - Rounding Down To Zero
**File:** `FeeDistributor.sol`
**Lines:** 41,46
**Function:** `depositFees()`

### Description
`amount * 1e18 / lpSupply` rounds down. When lpSupply exceeds amount * 1e18 the increment is 0 but the tokens are still pulled, so they are locked; the remainder of every deposit is also lost.

### Vulnerable Code
```solidity
41:             accFeesPerLpA += (amountA * PRECISION) / lpSupply;
// ...
46:             accFeesPerLpB += (amountB * PRECISION) / lpSupply;
```

### Impact
- **Loss Magnitude:** dust per deposit, 100% for very small deposits

### Proof of Concept
```solidity
// lpSupply = 2e36: depositFees(1e18, 0) -> accFeesPerLpA += 0
```

### Remediation
Carry the remainder or use higher precision (1e36).

**Gas Impact:** negligible

## [LOW] Finding #7: Swap fee accounting rounds down; fee can be zero for small swaps
**Pattern:** #7 - Rounding Leaks Value
**File:** `LiquidityPool.sol`
**Lines:** 90,104
**Function:** `swapAForB(), swapBForA()`

### Description
`amountIn * 30 / 10000` is 0 for amountIn < 334, so small swaps pay no tracked fee, and fees always round in the trader's favour.

### Vulnerable Code
```solidity
90:         uint256 feeA = (amountAIn * FEE_BPS) / 10000;
// ...
104:         uint256 feeB = (amountBIn * FEE_BPS) / 10000;
```

### Impact
- **Loss Magnitude:** dust

### Proof of Concept
```solidity
pool.swapAForB(333); // accumulatedFeesA unchanged
```

### Remediation
Round the fee up.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | accFeesPerLp rounds small deposits to 0 (#8) |
| 3 | Token amounts scaled to common precision before calculations | PASS |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | swap fee rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | PASS |  |

---

# State Validation Audit Report

**Contract:** FeeDistributor, LiquidityPool, PriceLib, ILiquidityPool
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 0

## [HIGH] Finding #8: Swap fees are counted in reserves and also paid out by distributeFees, making the pool insolvent
**Pattern:** #5 - state inconsistency (double counting)
**File:** `LiquidityPool.sol`
**Lines:** 90-94,104-108,114-123
**Function:** `swapAForB(), swapBForA(), distributeFees()`

### Description
The swap adds the whole amountIn (fee included) to reserveA, and separately adds the fee to accumulatedFeesA. distributeFees then transfers accumulatedFees out without reducing reserves. After a distribution the tracked reserves exceed the real balances, so pricing is wrong and the last LPs' removeLiquidity reverts because the pool cannot pay out the reserves it records.

### Vulnerable Code
```solidity
90:         uint256 feeA = (amountAIn * FEE_BPS) / 10000;
91:         accumulatedFeesA += feeA;
92: 
93:         tokenA.transferFrom(msg.sender, address(this), amountAIn);
94:         reserveA += amountAIn;
// ...
104:         uint256 feeB = (amountBIn * FEE_BPS) / 10000;
105:         accumulatedFeesB += feeB;
106: 
107:         tokenB.transferFrom(msg.sender, address(this), amountBIn);
108:         reserveB += amountBIn;
// ...
114:     function distributeFees() external nonReentrant {
115:         require(feeDistributor != address(0), "no distributor");
116:         uint256 feesA = accumulatedFeesA;
117:         uint256 feesB = accumulatedFeesB;
118:         accumulatedFeesA = 0;
119:         accumulatedFeesB = 0;
120:         if (feesA > 0) tokenA.transfer(feeDistributor, feesA);
121:         if (feesB > 0) tokenB.transfer(feeDistributor, feesB);
122:         emit FeesDistributed(feeDistributor, feesA, feesB);
123:     }
```

### Impact
- **Impact Severity:** LP funds paid twice; final withdrawals revert
- **Funds at Risk:** all accumulated fees, taken from LP principal

### Proof of Concept
```solidity
pool.swapAForB(1000e18); // reserveA +1000e18, accumulatedFeesA +3e18
pool.distributeFees(); // 3e18 A leaves
assertLt(tokenA.balanceOf(address(pool)), pool.reserveA());
// last LP: removeLiquidity(all) reverts on transfer
```

### Remediation
Add only `amountIn - fee` to reserves (and keep the fee aside), or do not pay fees separately and let them accrue to LPs in reserves.

**Gas Impact:** negligible

## [MEDIUM] Finding #9: ERC20 transfer/transferFrom return values ignored in pool and distributor
**Pattern:** #4 - Unchecked Return Values
**File:** `LiquidityPool.sol`
**Lines:** 50-51,81-82,93,96,107,110,120-121
**Function:** `addLiquidity(), removeLiquidity(), swapAForB(), swapBForA(), distributeFees()`

### Description
With tokens that return false, addLiquidity mints LP and updates reserves without receiving tokens, and swaps pay out without receiving input, so an attacker can drain the other side. FeeDistributor has the same issue in depositFees/claimFees.

### Vulnerable Code
```solidity
50:         tokenA.transferFrom(msg.sender, address(this), amountA);
51:         tokenB.transferFrom(msg.sender, address(this), amountB);
// ...
81:         tokenA.transfer(msg.sender, amountA);
82:         tokenB.transfer(msg.sender, amountB);
// ...
93:         tokenA.transferFrom(msg.sender, address(this), amountAIn);
```

### Impact
- **Impact Severity:** reserve theft with false-returning tokens

### Proof of Concept
```solidity
// tokenA.transferFrom returns false: swapAForB(1e24) pays out B without receiving A
```

### Remediation
Use SafeERC20 everywhere.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | depositFees silently skips when lpSupply == 0 (#4) |
| 4 | Return values from all function calls are checked | FAIL | ERC20 returns ignored (#6) |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | fee counted both in reserves and accumulatedFees (#2) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | setFeeDistributor onlyOwner |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Reentrancy Security Audit Report

**Contract:** FeeDistributor, LiquidityPool, PriceLib, ILiquidityPool
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | state updated before transfers |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | PASS | nonReentrant on state-changing functions |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS |  |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS |  |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] Swaps have no minimum output or deadline, so every swap can be sandwiched (LiquidityPool.sol:86-112)
8. [High] Swap fees are counted in reserves and also paid out by distributeFees, making the pool insolvent (LiquidityPool.sol:90-94,104-108,114-123)
3. [High] FeeDistributor pays fees on current LP balance with no reward debt, so LP tokens can be moved between addresses to claim the same fees repeatedly (FeeDistributor.sol:52-62)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-slippage | Swaps have no minimum output or deadline, so every swap can be sandwiched | LiquidityPool.sol:86-112 |
| 2 | Medium | audit-slippage | addLiquidity/removeLiquidity have no ratio or minimum checks; excess of one token is donated | LiquidityPool.sol:48-84 |
| 3 | High | audit-staking | FeeDistributor pays fees on current LP balance with no reward debt, so LP tokens can be moved between addresses to claim the same fees repeatedly | FeeDistributor.sol:52-62 |
| 4 | Medium | audit-staking | Fees sent by LiquidityPool.distributeFees are never added to accFeesPerLp and stay stuck | LiquidityPool.sol:114-123 |
| 5 | Medium | audit-staking | claimFees underflows and reverts after an LP's balance decreases | FeeDistributor.sol:54-58,66-67 |
| 6 | Low | audit-math-precision | accFeesPerLp truncation loses small fee deposits | FeeDistributor.sol:41,46 |
| 7 | Low | audit-math-precision | Swap fee accounting rounds down; fee can be zero for small swaps | LiquidityPool.sol:90,104 |
| 8 | High | audit-state-validation | Swap fees are counted in reserves and also paid out by distributeFees, making the pool insolvent | LiquidityPool.sol:90-94,104-108,114-123 |
| 9 | Medium | audit-state-validation | ERC20 transfer/transferFrom return values ignored in pool and distributor | LiquidityPool.sol:50-51,81-82,93,96,107,110,120-121 |
