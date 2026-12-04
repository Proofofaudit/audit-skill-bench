# Trail of Bits skills: solo run on forefy autonomous-audit case-008

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | LiquidityPool.addLiquidity, removeLiquidity, swapAForB, swapBForA, distributeFees; LP token transfer/approve (ERC20); FeeDistributor.depositFees, claimFees |
| Role-restricted | LiquidityPool.setFeeDistributor (owner); Ownable admin functions |
| Restricted (review required) | FeeDistributor.claimFees: entitlement computed from the caller's current LP balance |
| Contract-only | none |

## Step 1: Slither (30 results, 100 detectors, 13 contracts)

Triage: unchecked-transfer in all token moves (TP, M-03), incorrect-equality pending == 0 (FP), reentrancy-benign/events (FP, nonReentrant on every state-changing function and standard tokens), pragma mix and solc-version (informational), missing-inheritance, naming, immutable-states (informational).

## Step 2: Special features

No upgradeability. ERC conformance: LP token is OZ v5 ERC20. Token integration: two arbitrary pool tokens; internal reserves, no balance-delta accounting (fee-on-transfer tokens break reserves); return values unchecked.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

inheritance: LiquidityPool is ERC20, Ownable, ReentrancyGuard. vars-and-auth: accumulatedFeesA/B grow in swaps while reserveA/B also include the fee; FeeDistributor snapshots are per user and do not follow LP transfers.

## Step 4: Security properties

- reserveA <= tokenA.balanceOf(pool) and the same for B: violated after distributeFees (fees are paid out of tokens still counted in reserves).
- Total fees claimed <= total fees deposited: violated (LP transfers let several addresses claim the same history).
- claimFees never reverts for a holder with positive accrual: violated after the holder's LP balance drops.
- Swaps and liquidity operations execute at a price the user accepted: violated (no minOut or deadline).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: no slippage parameters on swaps or liquidity changes, so sandwiching is possible (M-02). DeFi: reserves are internal, so donation attacks on spotPrice do not work, but spotPrice is manipulable by swaps within one transaction and must not be used as an oracle.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Swap fees are paid out while still counted in reserves, making the pool insolvent | src/LiquidityPool.sol:86-123 (`swapAForB, swapBForA, distributeFees`) |
| H-02 | High | FeeDistributor uses the current LP balance; LP transfers let anyone claim past fees again | src/FeeDistributor.sol:52-62 (`claimFees`) |
| M-01 | Medium | claimFees and pendingFees revert after a holder's LP balance decreases | src/FeeDistributor.sol:54-55, 66-67 (`claimFees, pendingFees`) |
| M-02 | Medium | No slippage or deadline protection on swaps and liquidity changes | src/LiquidityPool.sol:48-112 (`addLiquidity, removeLiquidity, swapAForB, swapBForA`) |
| M-03 | Medium | ERC20 return values are ignored | src/LiquidityPool.sol:50-51, 81-82, 93, 96, 107, 110, 120-121 (`addLiquidity, removeLiquidity, swapAForB, swapBForA, distributeFees`) |
| L-01 | Low | Unbalanced addLiquidity keeps the excess token without minting for it | src/LiquidityPool.sol:53-65 (`addLiquidity`) |
| L-02 | Low | First depositor sets the price with no minimum liquidity lock | src/LiquidityPool.sol:54-55 (`addLiquidity`) |
| I-01 | Informational | Fee accrual rounding loses dust and fees deposited while LP supply is 0 are skipped | src/FeeDistributor.sol:37-50 (`depositFees`) |

### H-01: Swap fees are paid out while still counted in reserves, making the pool insolvent

Severity: High. Location: src/LiquidityPool.sol:86-123, `swapAForB, swapBForA, distributeFees`.

Each swap adds the full amountIn to reserveA (fee included, as in Uniswap v2) and also adds feeA to accumulatedFeesA. distributeFees transfers accumulatedFees to the distributor without reducing reserves. Afterwards reserveA exceeds the pool's tokenA balance, so the price uses phantom liquidity, and the last LPs to call removeLiquidity cannot be paid (the transfer fails or, with a false-returning token, pays nothing). The fee is effectively paid twice: once to LPs through the reserve and once to the distributor.

Recommendation: Exclude the fee from the reserves (reserveA += amountAIn - feeA) or subtract distributed fees from the reserves.

### H-02: FeeDistributor uses the current LP balance; LP transfers let anyone claim past fees again

Severity: High. Location: src/FeeDistributor.sol:52-62, `claimFees`.

pending = lpBalance * accFeesPerLp - lastSnapshot, where lastSnapshot starts at 0 for a new address. An LP who has claimed can transfer its LP tokens to a fresh address and claim the full accumulated history again, repeating until the distributor is empty. Likewise anyone who buys or flash-borrows LP tokens just before claiming receives fees accrued before they held them.

Recommendation: Use a reward-debt pattern updated on every LP balance change (hook in the LP token transfer), or stake LP in the distributor.

### M-01: claimFees and pendingFees revert after a holder's LP balance decreases

Severity: Medium. Location: src/FeeDistributor.sol:54-55, 66-67, `claimFees, pendingFees`.

If a holder claims and then removes or transfers part of its LP, lpBalance * accFeesPerLp can fall below lastSnapshot and the subtraction underflows. The holder cannot claim any newly deposited fees until accFeesPerLp grows enough, so fees accrued on its remaining LP are locked.

Recommendation: Track accrued rewards per user with a reward-debt pattern instead of subtracting a snapshot of the old balance.

### M-02: No slippage or deadline protection on swaps and liquidity changes

Severity: Medium. Location: src/LiquidityPool.sol:48-112, `addLiquidity, removeLiquidity, swapAForB, swapBForA`.

Swaps take no minimum output and liquidity functions take no minimum amounts. A searcher can sandwich every swap and extract the price impact.

Recommendation: Add amountOutMin / amountMin and deadline parameters.

### M-03: ERC20 return values are ignored

Severity: Medium. Location: src/LiquidityPool.sol:50-51, 81-82, 93, 96, 107, 110, 120-121, `addLiquidity, removeLiquidity, swapAForB, swapBForA, distributeFees`.

All transfer/transferFrom results are discarded in LiquidityPool and FeeDistributor (FeeDistributor.sol:40, 45, 59, 60). With a token that returns false, a user can add liquidity or swap without paying and receive real tokens.

Recommendation: Use SafeERC20.

### L-01: Unbalanced addLiquidity keeps the excess token without minting for it

Severity: Low. Location: src/LiquidityPool.sol:53-65, `addLiquidity`.

LP tokens are the min of the two ratios but both full amounts are added to reserves. The surplus of the over-supplied token is donated to existing LPs, and an attacker can front-run an add with a swap to skew the ratio.

Recommendation: Compute the optimal amounts and only pull those.

### L-02: First depositor sets the price with no minimum liquidity lock

Severity: Low. Location: src/LiquidityPool.sol:54-55, `addLiquidity`.

The first mint is sqrt(amountA * amountB) with no MINIMUM_LIQUIDITY burned. A first depositor with 1 wei LP can make one LP unit worth a large amount, so later small deposits round down to 0 LP and revert, or lose value to rounding.

Recommendation: Burn a minimum liquidity amount on the first mint.

### I-01: Fee accrual rounding loses dust and fees deposited while LP supply is 0 are skipped

Severity: Informational. Location: src/FeeDistributor.sol:37-50, `depositFees`.

(amount * 1e18) / lpSupply truncates, leaving unclaimable dust; when lpSupply is 0 the deposit is silently ignored while the event reports it.

Recommendation: Carry the remainder forward and revert when lpSupply is 0.

## fp-check: FALSE POSITIVE

- Reentrancy in swaps/addLiquidity: every state-changing function is nonReentrant.
- Donation attack on spotPrice: reserves are internal and do not read balanceOf.

## fp-check summary

8 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Exclude the fee from the reserves (reserveA += amountAIn - feeA) or subtract distributed fees from the reserves.
2. [High] H-02: Use a reward-debt pattern updated on every LP balance change (hook in the LP token transfer), or stake LP in the distributor.
3. [Medium] M-01: Track accrued rewards per user with a reward-debt pattern instead of subtracting a snapshot of the old balance.
4. [Medium] M-02: Add amountOutMin / amountMin and deadline parameters.
5. [Medium] M-03: Use SafeERC20.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
