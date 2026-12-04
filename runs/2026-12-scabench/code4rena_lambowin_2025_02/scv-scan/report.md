# scv-scan report: code4rena_lambowin_2025_02

Scope: files in `scope.txt` (7 files, 967 lines). Workflow: SKILL.md phases 1-4 (cheatsheet, grep pass A, semantic pass B, deep validation against reference files, report).

### Requirement Violation: `cashIn` mints `msg.value` instead of `amount`

**File:** `src/VirtualToken.sol` L72-L80
**Severity:** Medium

**Description:** `cashIn` pulls `amount` of the underlying token through `_transferAssetFromUser(amount)` when the underlying is an ERC20, but always mints `msg.value` vTokens. For an ERC20-backed VirtualToken, a whitelisted caller deposits `amount` tokens and receives 0 (or an unrelated ETH amount, while the ETH stays stuck in the contract), so deposited funds are lost and the 1:1 backing breaks.

**Code:**
```solidity
function cashIn(uint256 amount) external payable onlyWhiteListed {
    if (underlyingToken == LaunchPadUtils.NATIVE_TOKEN) {
        require(msg.value == amount, "Invalid ETH amount");
    } else {
        _transferAssetFromUser(amount);
    }
    _mint(msg.sender, msg.value);
```

**Recommendation:** Mint `amount` (and require `msg.value == 0` on the ERC20 path) so the minted value matches the requirement that was checked.

### Transaction-Ordering Dependence: pre-created Uniswap pair blocks launch pad creation

**File:** `src/LamboFactory.sol` L55-L73
**Severity:** Medium

**Description:** `createLaunchPad` deploys the token with `Clones.clone` (CREATE, address predictable from the factory nonce) and then calls `createPair(virtualLiquidityToken, quoteToken)`. Anyone watching the mempool, or simply predicting the next clone address, can create that pair first; `createPair` then reverts with `PAIR_EXISTS`, so every launch (and `createLaunchPadAndInitialBuy`) can be blocked at low cost.

**Code:**
```solidity
quoteToken = _deployLamboToken(name, tickname);
pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(virtualLiquidityToken, quoteToken);
```

**Recommendation:** Reuse the pair if it already exists (`getPair`), or deploy the clone with `cloneDeterministic` and a salt that includes `msg.sender`, so the address cannot be front-run.

### Transaction-Ordering Dependence: swaps without deadline

**File:** `src/LamboVEthRouter.sol` L85-L99
**Severity:** Low

**Description:** `buyQuote` and `sellQuote` accept `minReturn` but no deadline. A transaction held in the mempool can be executed much later at a price the user no longer wants, within the `minReturn` bound.

**Code:**
```solidity
function buyQuote(address quoteToken, uint256 amountXIn, uint256 minReturn) public payable nonReentrant
function sellQuote(address quoteToken, uint256 amountYIn, uint256 minReturn) public nonReentrant
```

**Recommendation:** Add a `deadline` parameter and `require(block.timestamp <= deadline)`.

### Off-By-One: buy refund keeps 1 wei and drops refunds of exactly 1 wei

**File:** `src/LamboVEthRouter.sol` L180-L183
**Severity:** Low

**Description:** `amountXIn + fee` equals the original input, so the refund condition `msg.value > amountXIn + fee + 1` and the amount `msg.value - amountXIn - fee - 1` always keep 1 wei of the user's excess ETH in the router, and an excess of exactly 1 wei is never refunded. Over many buys the router accrues dust that belongs to users.

**Code:**
```solidity
if (msg.value > (amountXIn + fee + 1)) {
    (bool success, ) = payable(msg.sender).call{value: msg.value - amountXIn - fee - 1}("");
```

**Recommendation:** Use `if (msg.value > amountXIn + fee)` and refund `msg.value - amountXIn - fee`.

## Discarded candidates

- Rebalance swaps with `amountOutMin = 0` (`LamboRebalanceOnUniwap.sol` L94-L113): false positive, `rebalance` reverts unless the contract ends with more WETH than it started with.
- `LamboToken.initialize` has no `initializer` modifier: guarded by `_totalSupply == 0` and called atomically by the factory right after cloning.
- `.call{value}` in router/VirtualToken (reentrancy): entry points are `nonReentrant`; VirtualToken burns before sending.
- `abi.encodePacked` in `UniswapV2Library.pairFor`: only fixed-size arguments, no collision.
- `pragma ^0.8.20`: recent version, no known critical bugs (outdated-compiler false positive).

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 2     |
| Low      | 2     |
| Info     | 0     |
