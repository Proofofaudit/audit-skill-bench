# sc-auditor security report: code4rena_bakerfi-invitational_2025_02

Skill: sc-auditor (Archethect) `/security-auditor`, commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8. Mode: default workflow, autonomous gates (MAP confirmed, HUNT selection 'all'), serial fallback (no Agent tool), Slither only, no Solodit, no checklist.

Scope: 20 files, rootDir `/projects/sandbox/calibration/scabench/code4rena_bakerfi-invitational_2025_02/src`.

| Section | Count |
|---|---|
| 1. Proved Findings | 3 |
| 2. Confirmed (Unproven) | 7 |
| 3. Detected Candidates | 1 |
| 4. Design Tradeoffs | 0 |
| 5. Discarded | 1 |

## 1. Proved Findings

### [HIGH] BF-001: VaultRouter PULL_TOKEN_FROM / PUSH_TOKEN_FROM / permit pull let anyone move tokens of any address that approved the router

- Location: `contracts/core/hooks/UseTokenActions.sol` lines 54-94, `pushTokenFrom / pullTokenFrom`
- Category: access_control; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (1) -> VERIFY sustained (1) -> verified

`VaultRouter.execute` is callable by anyone and dispatches `PULL_TOKEN_FROM`, `PUSH_TOKEN_FROM` and `PULL_TOKEN_WITH_PERMIT` with a `from`/`owner` address taken from calldata. The only check is that `from` has given the router enough allowance. Users must approve the router to use it, typically with large or unlimited allowances, so any attacker can transfer those tokens to themselves (`PUSH_TOKEN_FROM`) or pull them into the router and sweep them. A permit signature seen in the mempool can likewise be front-run and used to pull the owner's tokens into the router before the attacker sweeps them. The same applies to ERC4626 vault shares approved to the router (redeem with `owner` = victim).

**Impact:** Theft of all router-approved token balances of every user.

**Exploit sketch:**

1. victim.approve(router, max)
2. attacker: execute([PUSH_TOKEN_FROM(token, victim, attacker, 100e18)])

Numeric example: 100e18 stolen in one call (PoC)

**Proof:** Foundry PoC `test_exploit_BF001_routerStealsApprovals` PASS: attacker receives 100e18 of the victim's approved tokens.

**Remediation:** Require `from == msg.sender` (and `owner == msg.sender` for permit/redeem/withdraw) inside the router.

### [MEDIUM] BF-004: MultiStrategyVault withdrawals revert when any strategy holds zero assets

- Location: `contracts/core/MultiStrategy.sol` lines 160-175, `_deallocateAssets`
- Category: dos; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (1) -> VERIFY sustained (0) -> verified

`_deallocateAssets` computes each strategy's share `amount * currentAssets[i] / totalAssets` and calls `undeploy` on every strategy without skipping zero amounts. Supply strategies revert with `ZeroAmount` on `undeploy(0)`. A newly added strategy (`addStrategy` pushes weight 0), a strategy with weight 0, or one whose share rounds to 0 blocks every withdrawal from the vault until the manager rebalances or removes it. Rounding of each fraction also leaves dust undeployed.

**Impact:** All withdrawals revert (funds temporarily locked).

**Exploit sketch:**

1. deposit 10e18 with weights [10000, 0]
2. redeem reverts ZeroAmount

Numeric example: PoC

**Proof:** Foundry PoC `test_exploit_BF004_zeroAssetStrategyBlocksWithdraw` PASS (redeem reverts).

**Remediation:** Skip strategies with `fractAmount == 0`.

### [MEDIUM] BF-005: Permissionless StrategySupplyBase.harvest resets the baseline, so anyone can erase performance fees

- Location: `contracts/core/strategies/StrategySupplyBase.sol` lines 90-105, `harvest`
- Category: access_control; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (1) -> VERIFY sustained (1) -> verified

`StrategySupplyBase.harvest()` is external without `onlyOwner` and overwrites `_deployedAmount` with the current balance. The vault mints performance fees from the `balanceChange` returned by the strategy's harvest during `rebalance(HARVEST_VAULT)`. Anyone (for example a large depositor) can call the strategy's `harvest` first; the vault's harvest then sees no change and mints no fee. Together with `undeploy` not reducing `_deployedAmount` (BF-003), withdrawals are booked as losses on the next harvest, which also hides subsequent profit from fees.

**Impact:** Protocol loses all performance fees on supply strategies.

**Exploit sketch:**

1. strategy.harvest()
2. vault.rebalance([HARVEST])

Numeric example: 1e18 profit -> 0 fee shares (PoC); half redemption reported as ~-5e18 loss (PoC)

**Proof:** Foundry PoCs `test_exploit_BF005_anyoneHarvestSkipsPerformanceFee` (0 fee shares after 1e18 profit) and `test_exploit_BF005b_undeployLeavesDeployedAmount` (harvest after a 50% redemption returns < -2e18) PASS.

**Remediation:** Restrict harvest to the owner and update _deployedAmount on undeploy.

## 2. Confirmed (Unproven)

### [MEDIUM] BF-002: StrategySupplyERC4626 reports vault shares as assets and withdraws shares-denominated amounts as assets

- Location: `contracts/core/strategies/StrategySupplyERC4626.sol` lines 43-59, `_getBalance / _undeploy`
- Category: arithmetic; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (0) -> VERIFY sustained (0) -> judge_confirmed

`_getBalance` returns `_vault.balanceOf(address(this))`, a share balance, and `_deploy` returns the shares minted by `deposit`. These feed `totalAssets()` and `_deployedAmount`, which the BakerFi vault treats as asset amounts. `_undeploy(amount)` then calls `_vault.withdraw(amount, ...)`, where `amount` is an asset amount computed from those share-based numbers. As soon as the underlying vault's share price differs from 1 (any yield-bearing ERC4626), BakerFi's share price, harvest profit and withdrawal amounts are wrong: yield is never reported (no performance fees, depositors under-paid), and withdrawals request the wrong number of assets.

**Impact:** Mispriced vault shares and incorrect withdrawals for every ERC4626 supply strategy.

**Exploit sketch:**

1. strategy holds 100 shares worth 120 assets
2. totalAssets reports 100
3. new depositor buys BakerFi shares at a 20% discount

Numeric example: 100 shares @1.2 -> reported 100 instead of 120

**Proof:** Not run; repository mock vault has a fixed 1:1 share price.

**Remediation:** Return `_vault.convertToAssets(balanceOf)` from `_getBalance` and the asset amount from `_deploy`.

### [MEDIUM] BF-003: StrategySupplyBase.undeploy returns the requested amount instead of the amount actually withdrawn

- Location: `contracts/core/strategies/StrategySupplyBase.sol` lines 110-129, `undeploy`
- Category: accounting_entitlement; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

`undeploy` sends `withdrawalValue` (what the venue actually returned) to the vault but returns `amount`. `VaultBase._redeemInternal` and `MultiStrategy.removeStrategy` use the returned value as the amount received. Whenever the venue returns less (Morpho `withdraw` with share rounding, AAVE decimal conversion, ERC4626 share/asset mismatch from BF-002), the vault transfers more than it received, either failing the redemption or paying the withdrawer out of other users' assets. `removeStrategy` then re-allocates `strategyAssets` that the vault may not hold. In addition `undeploy` never reduces `_deployedAmount` (the `balance -= amount` local is discarded), which BF-005 relies on.

**Impact:** Withdrawals can over-pay at other holders' expense or revert; strategy removal can revert.

**Exploit sketch:**

1. redeem -> undeploy(100) returns 100 while 99 arrived
2. vault transfers 100

Numeric example: 1 wei to a few units per withdrawal

**Proof:** Not proven with the 1:1 mock (shortfall is 0 there).

**Remediation:** Return `withdrawalValue` and decrease `_deployedAmount`.

### [MEDIUM] BF-006: Leverage strategy swaps run without slippage protection by default

- Location: `contracts/core/strategies/StrategyLeverage.sol` lines 640-695, `_convertToCollateral / _convertToDebt`
- Category: economic_differential; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> judge_confirmed

`StrategyLeverageSettings` initialises `_maxSlippage = 0` ('By Default there is no slippage protection'), and `_convertToCollateral` / `_convertToDebt` only set `amountOutMinimum` when it is non-zero. Every deposit swaps the leveraged amount (deposit plus flash loan) and every withdrawal swaps collateral back with a zero minimum, so these large swaps can be sandwiched; the loss lands on vault share price.

**Impact:** Value extraction by sandwiching every deposit and withdrawal.

**Exploit sketch:**

1. front-run swap
2. victim deposit
3. back-run

**Proof:** Not run: requires a real AMM pool.

**Remediation:** Use an oracle-derived minimum by default; reject maxSlippage == 0.

### [LOW] BF-007: StrategyLeverage.harvest drops profit/loss whenever it adjusts debt

- Location: `contracts/core/strategies/StrategyLeverage.sol` lines 410-467, `harvest`
- Category: accounting_entitlement; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> judge_confirmed

When `harvest` has to deleverage (`deltaDebt > 0`), it returns `balanceChange = 0` but still sets `_deployedAssets = newDeployedAmount` (computed from balances read before the debt adjustment). Profit in that period escapes performance fees, and the baseline no longer reflects the post-adjustment position.

### [LOW] BF-008: Max deposit limit is checked against msg.sender, not the receiver

- Location: `contracts/core/VaultBase.sol` lines 249-254, `_depositInternal`
- Category: missing_validation; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

`getMaxDeposit` is enforced on `balanceOf(msg.sender)` while shares are minted to `receiver`. Depositing to another address (or transferring shares away) bypasses the per-wallet cap.

### [LOW] BF-009: StrategyLeverage.totalAssets prices collateral with maxAge 0 while operations use priceMaxAge

- Location: `contracts/core/strategies/StrategyLeverage.sol` lines 213-218, `totalAssets`
- Category: oracle; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

`totalAssets` (used for share pricing on deposit and withdraw) disables the staleness and confidence checks, while deploy/undeploy/harvest enforce the configured `priceMaxAge`/`priceMaxConf`. Shares can be minted or burned at a stale price.

### [LOW] BF-010: removeStrategy can divide by zero and re-allocates the requested amount instead of the received amount

- Location: `contracts/core/MultiStrategy.sol` lines 251-279, `removeStrategy`
- Category: state_machine_gap; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

`removeStrategy` subtracts the strategy's weight before `_allocateAssets(strategyAssets)`, which divides by `_totalWeight`; removing the last weighted strategy reverts. It also re-allocates `strategyAssets` rather than the amount `undeploy` actually returned, and the removed strategy (weight now 0) is still in the array during allocation.

## 3. Detected Candidates

### [INFORMATIONAL] BF-011: withdraw() rounds shares down, in the withdrawer's favour

- Location: `contracts/core/VaultBase.sol` lines 323-330, `withdraw`
- Category: arithmetic; confidence: Likely; proof: none; status: candidate
- DA chain: ATTACK sustained (-2) -> VERIFY degraded (-3) -> candidate

`withdraw`/`withdrawNative` convert assets to shares rounding down instead of up, contrary to ERC4626; `previewWithdraw` and `previewMint`/`mint` round the wrong way too.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [INFORMATIONAL] BF-012: Slither unchecked-transfer in VaultBase._redeemInternal

- Location: `contracts/core/VaultBase.sol` lines 413-421, `_redeemInternal`
- Category: token; confidence: Possible; proof: none; status: discarded
- DA chain: ATTACK invalidated (-6) -> VERIFY invalidated (-6) -> discarded

Raw transfer return values are ignored.

**Dismissal (DA chain):** Invalidated. / Invalidated.

## Static Analysis Summary

Slither (in-scope): high 6, medium 26, low 50, informational 46. Aderyn: not installed.

- arbitrary-send-erc20 (+permit): 3 (likely real)
- unchecked-transfer: 3 (false positive / no impact on review)
- unused-return: 12 (likely real)
- incorrect-equality/reentrancy/write-after-write/others: 110 (false positive / no impact on review)

## System Map Summary

- **VaultBase** (`contracts/core/VaultBase.sol`): Abstract ERC4626-like share vault: deposit/mint/withdraw/redeem (+native), withdrawal fee, performance fee on harvest, whitelist, max deposit.
- **Vault** (`contracts/core/Vault.sol`): Single-strategy vault; rebalance(HARVEST) mints performance fees.
- **MultiStrategy / MultiStrategyVault** (`contracts/core/MultiStrategyVault.sol`): Vault over several strategies with weights; deposits split by weight, withdrawals pro rata to strategy totalAssets; manager rebalances, changes weights, adds/removes strategies.
- **StrategySupplyBase (+ERC4626/AAVEv3/Morpho)** (`contracts/core/strategies/StrategySupplyBase.sol`): Owner-only deploy/undeploy into a lending venue; public harvest compares getBalance with _deployedAmount.
- **StrategyLeverage (+AAVEv3/MorphoBlue)** (`contracts/core/strategies/StrategyLeverage.sol`): Leveraged collateral/debt loop through ERC3156 flash loans, swaps via UseUnifiedSwapper, oracle-priced position.
- **VaultRouter / MultiCommand** (`contracts/core/VaultRouter.sol`): Public command router: pull/push tokens, permit, swaps, wrap, ERC4626 deposit/mint/withdraw/redeem.

Key invariants:

- INV-001: Tokens approved to the router can only be moved on behalf of the approver
- INV-002: Shareholders can always redeem pro rata to totalAssets
- INV-003: Strategy totalAssets and undeploy return values are in asset units and match what is transferred
- INV-004: Performance fee is charged on every realised profit exactly once
- INV-005: Leverage swaps execute near oracle price
