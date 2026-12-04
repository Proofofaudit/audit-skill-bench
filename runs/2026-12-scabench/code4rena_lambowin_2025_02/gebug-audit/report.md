# Security audit report: Lambo.win (LamboV2)

- **Audit date:** 2026-12-04
- **Source commit:** unknown (benchmark snapshot, scope.txt)
- **Chain:** Ethereum
- **Auditor:** gebug (gebug-brainstorm + gebug-work), focused mode `audit-only`
- **Bounty platform:** Code4rena

## Executive summary

- Scope: 7 files, 967 lines (601 nSLOC per contest README).
- **Raw findings produced by vuln-hunter**: 0 Critical + 0 High + 3 Medium + 3 Low + 0 Info.
- **Findings surviving skeptical-triager (Phase 6.5)**: 6 (3 Medium AFFIRM, 3 Low skip 6.5).
- **Findings surviving PoC severity recalibration (Phase 8)**: n/a, `audit-only` mode (poc_status NOT_BUILT, severity capped at HIGH pending PoC).
- **Findings recommended for bounty submission (K3)**: 0 by the strict K3 rule (requires PASSING PoC); 3 Medium recommended for PoC.
- No headline exploit: highest severity is Medium; `exploit/` directory intentionally omitted per Output Layout rules.

Coverage: fully code-walked VirtualToken, LamboFactory, LamboVEthRouter, LamboToken, LamboRebalanceOnUniwap, UniswapV2Library, LaunchPadUtils. PARTIAL: no fuzzing and no fork PoCs (no live RPC allowed in this run), so every finding is a HYPOTHESIS with poc_status NOT_BUILT.

## Scope

| Contract | LoC |
|---|---|
| src/VirtualToken.sol | 151 |
| src/LamboVEthRouter.sol | 189 |
| src/LamboFactory.sol | 84 |
| src/LamboToken.sol | 290 |
| src/rebalance/LamboRebalanceOnUniwap.sol | 169 |
| src/libraries/UniswapV2Library.sol | 59 |
| src/Utils/LaunchPadUtils.sol | 25 |

Attack-vector docs loaded: `amm.md`, `oracle-integration.md`.

## Findings summary

| # | Severity | Title | Contract | PoC status | Confidence |
|---|---|---|---|---|---|
| 1 | Medium | cashIn mints msg.value instead of amount | VirtualToken.sol | NOT_BUILT | 85 |
| 2 | Medium | Predictable clone address lets anyone pre-create the pair and block createLaunchPad | LamboFactory.sol | NOT_BUILT | 75 |
| 3 | Medium | Permissionless rebalance with zero slippage, amountOut ignored | LamboRebalanceOnUniwap.sol | NOT_BUILT | 65 |
| 4 | Low | Anyone can exhaust the 300 ETH per-block loan cap | VirtualToken.sol | NOT_BUILT | 60 |
| 5 | Low | previewRebalance sizes trades from raw balances | LamboRebalanceOnUniwap.sol | NOT_BUILT | 50 |
| 6 | Low | buyQuote refund withholds 1 wei | LamboVEthRouter.sol | NOT_BUILT | 70 |

## Detailed findings

### 1. [MEDIUM] cashIn mints msg.value instead of amount
`src/VirtualToken.sol:L72-L80`. For an ERC20 underlying, `_transferAssetFromUser(amount)` pulls `amount` (L76) but `_mint(msg.sender, msg.value)` (L78) mints 0. Deposits are locked and the depositor gets no vTokens. Fix: `_mint(msg.sender, amount)`.

### 2. [MEDIUM] Pair pre-creation DoS on createLaunchPad
`src/LamboFactory.sol:L57` uses `Clones.clone` (CREATE, nonce-based address). `L72` calls `createPair(virtualLiquidityToken, quoteToken)`. An attacker computes the next clone address and creates that pair on the Uniswap V2 factory first; createLaunchPad reverts with PAIR_EXISTS, the nonce does not advance, so all later launches revert too. Cost: one createPair call. Fix: salted `cloneDeterministic` with caller-bound salt, or reuse an existing pair.

### 3. [MEDIUM] Rebalance is permissionless and slippage-free
`src/rebalance/LamboRebalanceOnUniwap.sol:L62` has no access control; `L97` and `L113` pass minReturn 0; `amountOut` (L73) is never checked; the only guard is `profit > 0` (L68). A searcher sandwiches the vETH/WETH V3 pool around a rebalance that nets the contract 1 wei and keeps the rest. `directionMask` is caller-controlled (L76, L80-84). Fix: keeper-only access, enforce `amountOut` as minReturn, validate mask.

### 4. [LOW] Per-block loan cap griefing
`src/VirtualToken.sol:L93` global 300 ether cap; `src/LamboFactory.sol:L65-L74` lets anyone take the full cap in one call. Gas-only grief of launches in the same block.

### 5. [LOW] previewRebalance uses balances not price
`src/rebalance/LamboRebalanceOnUniwap.sol:L129-L145`. Balances in a concentrated-liquidity pool do not track price, and donations shift the computed amountIn.

### 6. [LOW] 1 wei refund shortfall
`src/LamboVEthRouter.sol:L180-L183` refunds `msg.value - amountXIn - fee - 1`; dust is stuck in the router.

## Fuzzing summary

Not run in this benchmark run (reduced mode, see run.md). Invariants that would be asserted: vETH `balance >= debt` per holder, `totalSupply(vETH) - sum(debt) <= underlying held`, router holds no ETH after each call.

## Methodology

- Static analysis: Slither (9 results, all triaged; arbitrary-send-eth hits are by-design payouts, unused-return hits feed finding 3).
- Manual: vuln-hunter checklist applied inline per subsystem (token/vETH, factory, router, rebalance).
- Skeptical-triager pass on Medium candidates: all AFFIRM (no Defense Inventory, defender inventory incomplete).
- PoC: not built (no fork RPC).

## Honest negative notes

- vETH transfer out of the pair is blocked by `_debt` (`VirtualToken.sol:L145`): by design, virtual liquidity cannot leave the pool. Rejected as a finding (code-path falsifier, intended behavior per README).
- `LamboToken.initialize` on the implementation is callable by anyone (`LamboToken.sol:L34`): no funds or roles attached, rejected.
- Owner fee transfers can revert if owner rejects ETH: owner is trusted per README, rejected (bounty scope).

## Cite verification

All file:line citations were checked against the source in `src/`.
