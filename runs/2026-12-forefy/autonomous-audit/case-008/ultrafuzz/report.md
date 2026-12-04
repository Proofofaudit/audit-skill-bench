# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Swap fees are kept in the reserves and also paid out by distributeFees, so the pool becomes insolvent](#h-01---swap-fees-are-kept-in-the-reserves-and-also-paid-out-by-distributefees-so-the-pool-becomes-insolvent) |
| H-02 | [[H-02] - FeeDistributor uses the current LP balance with an absolute snapshot, so new or transferred LP tokens claim past fees](#h-02---feedistributor-uses-the-current-lp-balance-with-an-absolute-snapshot-so-new-or-transferred-lp-tokens-claim-past-fees) |
| H-03 | [[H-03] - Fees sent by distributeFees are not credited in FeeDistributor and stay locked](#h-03---fees-sent-by-distributefees-are-not-credited-in-feedistributor-and-stay-locked) |
| H-04 | [[H-04] - Swaps have no minimum output or deadline, so traders can be sandwiched](#h-04---swaps-have-no-minimum-output-or-deadline-so-traders-can-be-sandwiched) |
| M-01 | [[M-01] - claimFees reverts when an LP's balance falls below its snapshot, locking its future fees](#m-01---claimfees-reverts-when-an-lps-balance-falls-below-its-snapshot-locking-its-future-fees) |
| M-02 | [[M-02] - ERC20 transfer and transferFrom return values are ignored](#m-02---erc20-transfer-and-transferfrom-return-values-are-ignored) |

The report contains 6 issues, with severity distribution 4 high, 2 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-008`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 37s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Swap fees are kept in the reserves and also paid out by distributeFees, so the pool becomes insolvent

swapAForB adds the full amountAIn (fee included) to reserveA and also adds the fee to accumulatedFeesA. distributeFees then transfers accumulatedFees out of the pool without reducing the reserves. After each distribution the recorded reserves exceed the real token balance; LPs withdraw against the inflated reserves and swaps price against them, so the last LPs to remove liquidity cannot be paid.

### Severity

- **Impact**: High: LP principal equal to all distributed fees is missing; the last withdrawers lose funds.
- **Likelihood**: High: distributeFees is permissionless and every swap accrues fees.
- **Source nodes**: `dynamic:threat:accounting:fees-double-counted-in-reserves`
- **Location**: `LiquidityPool.sol` lines 86-123, `swapAForB, swapBForA, distributeFees`

### Proof of Concept

1. LPs add 1000 A / 1000 B.
2. Traders swap; accumulatedFeesA = 30, reserveA includes those 30.
3. Anyone calls distributeFees: 30 A leave the pool but reserveA is unchanged; the last LP's removeLiquidity transfer of A fails for lack of balance.

### Remediation

Exclude the fee from the reserves (reserveA += amountAIn - feeA) or subtract distributed fees from the reserves.

## [H-02] - FeeDistributor uses the current LP balance with an absolute snapshot, so new or transferred LP tokens claim past fees

pending is `lpBalance * accFeesPerLp - lastSnapshot[user]`, where lastSnapshot is set only at claim time. An address that never claimed has lastSnapshot 0, so it is paid for the whole history of accFeesPerLp on its current balance, even if it acquired the LP tokens a moment ago. An attacker can claim, transfer the LP tokens to a fresh address, claim again, and repeat, draining all fees held by the distributor.

### Severity

- **Impact**: High: All deposited fees can be stolen from honest LPs.
- **Likelihood**: High: LP tokens are freely transferable ERC20s; no privilege needed.
- **Source nodes**: `dynamic:threat:fees:distributor-snapshot`
- **Location**: `FeeDistributor.sol` lines 52-62, `claimFees`

### Proof of Concept

1. Fees of 100 A are deposited while supply is 1000 LP (acc = 0.1 A per LP).
2. Attacker buys 500 LP and claims 50 A.
3. Attacker sends the 500 LP to a new address and claims 50 A again; the distributor is empty and other LPs cannot claim.

### Remediation

Use reward-debt accounting updated on every LP balance change (hook LP transfers, or stake LP tokens in the distributor).

## [H-03] - Fees sent by distributeFees are not credited in FeeDistributor and stay locked

LiquidityPool.distributeFees sends tokens to the distributor with a plain transfer. FeeDistributor only updates accFeesPerLp inside depositFees, which pulls tokens with transferFrom. Fees pushed by the pool never increase accFeesPerLp, so LPs cannot claim them and FeeDistributor has no function to recover them.

### Severity

- **Impact**: High: All protocol swap fees are locked in the distributor.
- **Likelihood**: High: Every distribution.
- **Source nodes**: `dynamic:threat:fees:distribution-unaccounted`
- **Location**: `LiquidityPool.sol` lines 114-123; FeeDistributor.sol 37-50, `distributeFees, FeeDistributor.depositFees`

### Proof of Concept

1. Swaps accrue fees; anyone calls distributeFees.
2. FeeDistributor's balance rises but accFeesPerLpA is unchanged; claimFees reverts with NothingToClaim.

### Remediation

Have the pool approve and call depositFees, or let FeeDistributor account for balance increases.

## [H-04] - Swaps have no minimum output or deadline, so traders can be sandwiched

swapAForB and swapBForA take only the input amount. A front-runner can move the price before the trade and back after it, and the victim receives whatever output results.

### Severity

- **Impact**: High: Traders lose a large part of the trade value to MEV.
- **Likelihood**: Medium: Public mempool sandwiching is routine.
- **Source nodes**: `dynamic:threat:swap:no-slippage`
- **Location**: `LiquidityPool.sol` lines 86-112, `swapAForB, swapBForA`

### Proof of Concept

1. Victim submits swapAForB(100).
2. Attacker front-runs with a large swapAForB, victim executes at a worse price, attacker back-runs swapBForA for a profit.

### Remediation

Add `minAmountOut` and `deadline` parameters.

## [M-01] - claimFees reverts when an LP's balance falls below its snapshot, locking its future fees

If an LP claims and later reduces its LP balance (removes liquidity or transfers), `lpBalance * accFeesPerLp / PRECISION` can be lower than lastSnapshot, and the subtraction underflows. claimFees and pendingFees revert until accFeesPerLp grows enough, so fees earned are blocked, possibly forever.

### Severity

- **Impact**: Medium: Affected LPs cannot claim fees they earned.
- **Likelihood**: Medium: Normal LP behaviour (partial withdrawal after a claim).
- **Source nodes**: `dynamic:threat:fees:distributor-snapshot`
- **Location**: `FeeDistributor.sol` lines 54-55, 66-67, `claimFees, pendingFees`

### Proof of Concept

1. Alice holds 100 LP and claims with acc = 1; snapshot = 100.
2. Alice removes 60 LP; acc rises to 2.
3. claimFees computes 40*2 - 100 and reverts.

### Remediation

Track per-user reward debt and accrued-but-unclaimed fees, updated on balance changes.

## [M-02] - ERC20 transfer and transferFrom return values are ignored

Token calls ignore the returned bool. With a pool token that returns false, addLiquidity and swaps credit reserves and mint LP tokens without receiving tokens, letting an attacker withdraw other LPs' tokens.

### Severity

- **Impact**: High: Free LP tokens or swap input can be used to drain the pool.
- **Likelihood**: Low: Only with tokens that return false instead of reverting.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `LiquidityPool.sol` lines 50-51, 81-82, 93, 96, 107, 110, 120-121; FeeDistributor.sol 40, 45, 59-60, `addLiquidity, removeLiquidity, swaps, distributeFees, depositFees, claimFees`

### Proof of Concept

1. tokenA returns false on failed transferFrom.
2. Attacker calls swapAForB(1e24) without balance and receives tokenB.

### Remediation

Use SafeERC20.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Unbalanced addLiquidity donates the excess token to existing LPs | `defensive-hardening` | Requires careless user input (unbalanced amounts); Low at most. |

## Goal search coverage

- `dynamic:threat:accounting:fees-double-counted-in-reserves`: 1 finding (promoted)
- `dynamic:threat:fees:distributor-snapshot`: 2 findings (promoted)
- `dynamic:threat:fees:distribution-unaccounted`: 1 finding (promoted)
- `dynamic:threat:swap:no-slippage`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:liquidity:unbalanced-deposit`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
