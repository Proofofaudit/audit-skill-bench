# sc-auditor security report: code4rena_lambowin_2025_02

Skill: sc-auditor (Archethect) `/security-auditor`, commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8. Mode: default workflow, autonomous gates (MAP confirmed, HUNT selection 'all'), serial fallback (no Agent tool), Slither only, no Solodit, no checklist.

Scope: 7 files, rootDir `/projects/sandbox/calibration/scabench/code4rena_lambowin_2025_02/src`.

| Section | Count |
|---|---|
| 1. Proved Findings | 2 |
| 2. Confirmed (Unproven) | 3 |
| 3. Detected Candidates | 1 |
| 4. Design Tradeoffs | 1 |
| 5. Discarded | 2 |

## 1. Proved Findings

### [MEDIUM] HS-001: VirtualToken.cashIn mints msg.value instead of the deposited amount for ERC20 underlyings

- Location: `src/VirtualToken.sol` lines 72-80, `cashIn`
- Category: validation; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (0) -> VERIFY sustained (0) -> verified

`cashIn(amount)` handles two underlying types. For a native underlying it checks `msg.value == amount`; for an ERC20 underlying it pulls `amount` tokens with `safeTransferFrom`. In both cases it then mints `msg.value` vTokens. For an ERC20-backed VirtualToken a whitelisted depositor receives 0 vTokens for `amount` tokens (funds lost to the contract), and a call with ETH attached and `amount = 0` mints vTokens equal to the ETH sent although no ERC20 was deposited; those vTokens can then be cashed out against the ERC20 backing of other holders. `takeLoan` is also `payable` with no use of msg.value, so ETH sent there is stuck.

**Impact:** Loss of deposited underlying for whitelisted users of any non-native VirtualToken, and unbacked vToken supply redeemable against the ERC20 reserve (breaks INV-001).

**Exploit sketch:**

1. cashIn(100e18) with msg.value = 0: 100e18 underlying pulled, 0 vToken minted
2. cashIn{value: 1 ether}(0): 1e18 vToken minted, no underlying pulled
3. cashOut(1e18): receives 1e18 underlying belonging to other depositors

Numeric example: deposit 100e18 USDC-like token -> 0 vToken; send 1 ETH -> 1e18 vToken redeemable for 1e18 underlying

**Proof:** Foundry PoC `test_exploit_HS001_cashInMintsMsgValue` (.sc-auditor-work/pocs/test/Exploit.t.sol) PASS: 100e18 underlying pulled for 0 minted; 1 ETH minted 1e18 vToken with no underlying.

**Remediation:** Mint `amount` and require `msg.value == 0` on the ERC20 path; remove `payable` from takeLoan.

### [MEDIUM] HS-003: Global MAX_LOAN_PER_BLOCK can be consumed by anyone through direct createLaunchPad calls, blocking launches

- Location: `src/VirtualToken.sol` lines 88-100, `takeLoan`
- Category: dos; confidence: Likely; proof: foundry_poc; status: verified
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> verified

`LamboFactory.createLaunchPad` can be called by anyone, and the caller chooses `virtualLiquidityAmount`. `VirtualToken.takeLoan` enforces one global budget of `MAX_LOAN_PER_BLOCK = 300 ether` per block across all launches. An attacker can spend the whole budget in the first transaction of each block (for example by placing a 300-ether launch at the top of the block), making every honest launch in that block revert. Each griefing launch also mints 300 ether of unbacked, debt-locked vETH into a spam pair.

**Impact:** Sustained denial of service of token launches for the cost of one createLaunchPad per block; spam pools with maximal virtual liquidity.

**Exploit sketch:**

1. createLaunchPad(.., 300 ether, vETH)
2. honest createLaunchPadAndInitialBuy reverts

Numeric example: 300 ether loaned by attacker -> honest 1 ether loan reverts in same block

**Proof:** Foundry PoC `test_exploit_HS002_loanCapGrief` PASS at VirtualToken level (a valid factory borrows 300 ether, the next loan in the block reverts). The end-to-end path through createLaunchPad needs the mainnet Uniswap factory and was not run.

**Remediation:** Restrict createLaunchPad to the router or cap virtualLiquidityAmount per launch; make the budget per creator.

## 2. Confirmed (Unproven)

### [MEDIUM] HS-002: Anyone can permanently block LamboFactory.createLaunchPad by pre-creating the Uniswap pair for the next clone address

- Location: `src/LamboFactory.sol` lines 54-83, `createLaunchPad`
- Category: dos; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (0) -> VERIFY sustained (0) -> judge_confirmed

`_deployLamboToken` deploys the meme token with `Clones.clone`, which uses CREATE, so its address is fully determined by the factory address and nonce. `createLaunchPad` then calls `UniswapV2Factory.createPair(virtualLiquidityToken, quoteToken)`, which reverts when the pair already exists. An attacker can call `createPair(vETH, nextCloneAddress)` beforehand. Because the whole `createLaunchPad` transaction reverts, the factory nonce is not incremented and the same clone address is computed on every retry, so the factory (and `LamboVEthRouter.createLaunchPadAndInitialBuy`) is bricked for that virtual token with a single transaction.

**Impact:** Permanent denial of service of token launches for a whitelisted virtual token; requires redeploying the factory.

**Exploit sketch:**

1. A = address predicted from LamboFactory nonce
2. UniswapV2Factory.createPair(vETH, A)
3. createLaunchPad(...) -> createPair reverts PAIR_EXISTS, nonce rolls back, all later launches revert

Numeric example: one createPair transaction (~2.5M gas) blocks all future launches

**Proof:** Foundry PoC not run: the pair factory is the hardcoded mainnet UniswapV2Factory (0x5C69...) and its 0.5.16 bytecode is unavailable offline; mainnet fork not allowed in this run.

**Remediation:** Use `Clones.cloneDeterministic` with a salt that includes msg.sender/block data, or check `getPair` and reuse an existing empty pair.

### [LOW] HS-004: Permissionless rebalance swaps with zero minReturn and ignores amountOut, so MEV bots can capture rebalancing profit

- Location: `src/rebalance/LamboRebalanceOnUniwap.sol` lines 62-114, `rebalance`
- Category: economic_differential; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> judge_confirmed

`rebalance(directionMask, amountIn, amountOut)` is callable by anyone. It flash-borrows WETH from Morpho and swaps through the OKX router with `minReturn = 0`; the caller-supplied `amountOut` is decoded but never enforced. The only check is that the contract's WETH balance increased by at least 1 wei. A searcher can sandwich or pre-trade the vETH/WETH pool and then trigger `rebalance` with an amount that leaves the contract a dust profit, keeping the arbitrage value that the rebalancer is meant to capture for the protocol.

**Impact:** Protocol rebalancing profit is extractable by third parties; the contract itself cannot lose principal because of the profit check.

**Exploit sketch:**

1. front-run swap in V3 pool
2. rebalance(mask, amountIn, any)
3. back-run swap

Numeric example: imbalance worth 1 ETH of arbitrage -> contract gets 1 wei, searcher ~1 ETH minus gas

**Proof:** Not run: depends on mainnet Morpho, OKX router and the V3 pool; no fork available.

**Remediation:** Enforce `amountOut` as minReturn and restrict rebalance to a keeper role.

### [INFORMATIONAL] HS-007: _buyQuote keeps 1 wei of every overpayment and the router has no sweep

- Location: `src/LamboVEthRouter.sol` lines 179-182, `_buyQuote`
- Category: economic_differential; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-2) -> VERIFY sustained (-2) -> judge_confirmed

The refund in `_buyQuote` subtracts an extra 1 wei and is skipped when the overpayment is exactly 1 wei. The retained wei, and any ETH sent to `receive()`, remain in the router because it has no sweep function.

**Proof:** Not run (Uniswap pair needed).

**Remediation:** Refund msg.value - amountXIn - fee when positive.

## 3. Detected Candidates

### [LOW] HS-005: previewRebalance derives direction and size from raw V3 pool token balances instead of price

- Location: `src/rebalance/LamboRebalanceOnUniwap.sol` lines 116-148, `previewRebalance`
- Category: economic_differential; confidence: Possible; proof: none; status: candidate
- DA chain: ATTACK degraded (-3) -> VERIFY degraded (-3) -> candidate

`previewRebalance` decides the trade direction and `amountIn` from the pool's raw WETH and vETH balances, aiming at equal balances. For a Uniswap V3 pool the token balances depend on where liquidity sits and are changed by direct donations, so equal balances do not correspond to a 1:1 price. Keepers using this preview get wrong sizes or directions; donations can steer it.

**Impact:** Rebalancing becomes ineffective or reverts; no direct loss because of the profit check.

**Exploit sketch:**

1. transfer vETH to pool
2. keeper calls previewRebalance -> wrong direction

**Proof:** Not run (needs V3 pool state).

**Remediation:** Compute the target from slot0 sqrtPrice and liquidity.

## 4. Design Tradeoffs

### [LOW] HS-008: Trading directly on the vETH/meme V2 pair bypasses the router fee

- Location: `src/LamboVEthRouter.sol` lines 85-99, `buyQuote/sellQuote`
- Category: design_tradeoff; confidence: Likely; proof: none; status: judge_confirmed
- DA chain: ATTACK sustained (-1) -> VERIFY sustained (-1) -> judge_confirmed

The protocol fee is only taken in `LamboVEthRouter`. Anyone holding vETH (available on the vETH/WETH Uniswap V3 pool) can trade the meme token directly on the V2 pair and pay no protocol fee.

## 5. Discarded

### [LOW] HS-006: rebalance accepts arbitrary directionMask bits that are OR-ed into the OKX pool word

- Location: `src/rebalance/LamboRebalanceOnUniwap.sol` lines 71-87, `onMorphoFlashLoan`
- Category: missing_validation; confidence: Possible; proof: none; status: discarded
- DA chain: ATTACK degraded (-4) -> VERIFY invalidated (-6) -> discarded

directionMask is user-supplied and OR-ed into the pool word passed to the OKX router; values other than 0 or 1<<255 are not rejected.

**Dismissal (DA chain):** Profit check fully blocks a harmful outcome; only well-formed profitable trades succeed. / Invalidated: no loss path.

### [INFORMATIONAL] HS-009: Slither arbitrary-send-eth in router, VirtualToken and rebalancer

- Location: `src/VirtualToken.sol` lines 132-140, `_transferAssetToUser`
- Category: validation; confidence: Possible; proof: none; status: discarded
- DA chain: ATTACK invalidated (-7) -> VERIFY invalidated (-7) -> discarded

ETH recipients are msg.sender (after burning/transferring its own tokens), owner(), or WETH.

**Dismissal (DA chain):** Invalidated: recipients are not arbitrary. / Invalidated.

## Static Analysis Summary

Slither (in-scope): high 4, medium 4, low 1, informational 14. Aderyn: not installed.

- arbitrary-send-eth: 4 (false positive / no impact on review)
- unused-return: 4 (false positive / no impact on review)
- reentrancy-events: 1 (false positive / no impact on review)
- low-level-calls/naming-convention: 14 (false positive / no impact on review)

## System Map Summary

- **VirtualToken** (`src/VirtualToken.sol`): vETH: 1:1 wrapper of an underlying (native ETH or ERC20) that whitelisted actors cash in/out; valid factories mint unbacked 'loans' to pools that are locked by a per-address debt check in _update.
- **LamboFactory** (`src/LamboFactory.sol`): Deploys LamboToken clones, creates a UniswapV2 pair vETH/meme, borrows virtual vETH into the pair, adds 1e8 meme and burns the LP.
- **LamboVEthRouter** (`src/LamboVEthRouter.sol`): ETH<->meme router: wraps ETH to vETH (cashIn), swaps on the V2 pair, unwraps (cashOut) on sells; charges feeRate/10000 to owner.
- **LamboRebalanceOnUniwap** (`src/rebalance/LamboRebalanceOnUniwap.sol`): UUPS keeper contract that flash-borrows WETH from Morpho and arbitrages the vETH/WETH Uniswap V3 pool back to 1:1 through the OKX router, requiring profit > 0.
- **LamboToken** (`src/LamboToken.sol`): Minimal ERC20 meme token clone; initialize mints 1e8*1e18 to caller once.
- **UniswapV2Library** (`src/libraries/UniswapV2Library.sol`): pairFor/getReserves/getAmountOut with hardcoded mainnet init code hash.
- **LaunchPadUtils** (`src/Utils/LaunchPadUtils.sol`): Constants (NATIVE_TOKEN, TOTAL_AMOUNT_OF_QUOTE_TOKEN, mainnet addresses).

Key invariants:

- INV-001: vETH minted by cashIn equals underlying received (1:1 backing for non-loan supply)
- INV-002: An address's spendable vETH is balance - _debt; loan vETH never leaves the pool
- INV-003: Anyone can launch a token: createLaunchPad stays live
- INV-004: Users receive at least minReturn and all excess ETH is refunded or paid as fee
- INV-005: Rebalancing returns the vETH/WETH pool towards 1:1 and profit accrues to the protocol, not to third parties
- INV-006: Total ETH held by VirtualToken >= vETH supply - total debt (redeemability)
