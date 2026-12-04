# Smart Contract Security Audit Report (auditmos skills)

**Project:** Lambo.win (code4rena 2025-02)
**Files Analyzed:** src/LamboFactory.sol, src/LamboToken.sol, src/LamboVEthRouter.sol, src/VirtualToken.sol, src/rebalance/LamboRebalanceOnUniwap.sol, src/Utils/LaunchPadUtils.sol, src/libraries/UniswapV2Library.sol
**Skills applied:** audit-state-validation, audit-reentrancy, audit-math-precision, audit-slippage, audit-oracle, audit-lending
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 4 | Low: 5

---

## [HIGH] 1. Anyone can permanently block LamboFactory by pre-creating the Uniswap pair for the next clone address
**Skill:** audit-state-validation  
**Pattern:** #3 (Unexpected inputs / predictable state)  
**File:** `src/LamboFactory.sol`  
**Lines:** 55-80  
**Function:** `createLaunchPad / _deployLamboToken`

### Description
Clones.clone uses CREATE, so the next LamboToken address is fully determined by the factory's nonce. createLaunchPad then calls UniswapV2Factory.createPair(vETH, quoteToken), which reverts with PAIR_EXISTS if the pair already exists. An attacker computes the next clone address and calls createPair on the public Uniswap factory first. A failed createLaunchPad does not consume the nonce, so every later call targets the same address and reverts.

### Vulnerable Code
```solidity
55:     function _deployLamboToken(string memory name, string memory tickname) internal returns (address quoteToken) {
56:         // Create a deterministic clone of the LamboToken implementation
57:         quoteToken = Clones.clone(lamboTokenImplementation);
58: 
59:         // Initialize the cloned LamboToken
60:         LamboToken(quoteToken).initialize(name, tickname);
61: 
62:         emit TokenDeployed(quoteToken);
63:     }
64: 
65:     function createLaunchPad(
66:         string memory name,
67:         string memory tickname,
68:         uint256 virtualLiquidityAmount,
69:         address virtualLiquidityToken
70:     ) public onlyWhiteListed(virtualLiquidityToken) nonReentrant returns (address quoteToken, address pool) {
71:         quoteToken = _deployLamboToken(name, tickname);
72:         pool = IPoolFactory(LaunchPadUtils.UNISWAP_POOL_FACTORY_).createPair(virtualLiquidityToken, quoteToken);
73: 
74:         VirtualToken(virtualLiquidityToken).takeLoan(pool, virtualLiquidityAmount);
75:         IERC20(quoteToken).safeTransfer(pool, LaunchPadUtils.TOTAL_AMOUNT_OF_QUOTE_TOKEN);
76: 
77:         // Directly minting to address(0) will cause Dexscreener to not display LP being burned
78:         // So, we have to mint to address(this), then send it to address(0).
79:         IPool(pool).mint(address(this));
80:         IERC20(pool).safeTransfer(address(0), IERC20(pool).balanceOf(address(this)));
```

### Impact
Attack Vector: Direct, permissionless, one cheap transaction. All launches through this factory (and createLaunchPadAndInitialBuy) are DoS'd permanently; a new factory must be deployed and whitelisted.

### Proof of Concept
```solidity
address next = vm.computeCreateAddress(address(factory), vm.getNonce(address(factory)));
IUniswapV2Factory(UNI).createPair(vETH, next);
vm.expectRevert(); factory.createLaunchPad('A','A',10 ether, vETH);
```

### Remediation
Deploy clones with cloneDeterministic and a salt including msg.sender and a counter, or handle an existing pair (getPair) instead of reverting.

---

## [MEDIUM] 2. Permissionless createLaunchPad lets anyone exhaust the 300 ether per-block virtual loan cap for free
**Skill:** audit-lending  
**Pattern:** #12 (Dust/limit griefing)  
**File:** `src/VirtualToken.sol`  
**Lines:** 88-100  
**Function:** `takeLoan (via LamboFactory.createLaunchPad)`

### Description
createLaunchPad has no access control or fee and takes a vETH loan of a caller-chosen size. The loan costs the caller nothing because vETH is minted into the pool. Calling it with virtualLiquidityAmount = 300 ether at the start of each block fills MAX_LOAN_PER_BLOCK, so legitimate launches revert with 'Loan limit per block exceeded'.

### Vulnerable Code
```solidity
88:     function takeLoan(address to, uint256 amount) external payable onlyValidFactory {
89:         if (block.number > lastLoanBlock) {
90:             lastLoanBlock = block.number;
91:             loanedAmountThisBlock = 0;
92:         }
93:         require(loanedAmountThisBlock + amount <= MAX_LOAN_PER_BLOCK, "Loan limit per block exceeded");
94: 
95:         loanedAmountThisBlock += amount;
96:         _mint(to, amount);
97:         _increaseDebt(to, amount);
98: 
99:         emit LoanTaken(to, amount);
100:     }
```

### Impact
Launch DoS for honest users at only gas cost; also spams worthless pools and tokens.

### Proof of Concept
```solidity
vm.roll(n); factory.createLaunchPad('x','x',300 ether, vETH); // attacker
vm.expectRevert('Loan limit per block exceeded'); router.createLaunchPadAndInitialBuy{value:1 ether}(factory,'y','y',10 ether,1 ether);
```

### Remediation
Gate createLaunchPad to the router or charge a creation fee; cap per-caller loans.

---

## [MEDIUM] 3. createLaunchPadAndInitialBuy performs the initial buy with minReturn = 0
**Skill:** audit-slippage  
**Pattern:** #1 (No Slippage Parameter)  
**File:** `src/LamboVEthRouter.sol`  
**Lines:** 41-57  
**Function:** `createLaunchPadAndInitialBuy()`

### Description
The creator's initial buy calls _buyQuote(quoteToken, buyAmount, 0). The pool and its address are visible in the mempool transaction, and the token is predictable, so a searcher can front-run by creating/buying right after the pool exists within the same block ordering (or by bundling) and sell into the creator's buy.

### Vulnerable Code
```solidity
41:     function createLaunchPadAndInitialBuy(
42:         address lamboFactory,
43:         string memory name,
44:         string memory tickname,
45:         uint256 virtualLiquidityAmount,
46:         uint256 buyAmount
47:     ) public payable nonReentrant returns (address quoteToken, address pool, uint256 amountYOut) {
48:         require(VirtualToken(vETH).isValidFactory(lamboFactory), "only Validfactory");
49:         (quoteToken, pool) = LamboFactory(lamboFactory).createLaunchPad(
50:             name,
51:             tickname,
52:             virtualLiquidityAmount,
53:             address(vETH)
54:         );
55: 
56:         amountYOut = _buyQuote(quoteToken, buyAmount, 0);
57:     }
```

### Impact
Creator's initial buy can be sandwiched with no bound on loss.

### Proof of Concept
```solidity
bundle: [creator tx creates pool] -> attacker buyQuote -> creator buy executes with minReturn 0 -> attacker sellQuote
```

### Remediation
Add a minReturn (and deadline) argument to createLaunchPadAndInitialBuy.

---

## [MEDIUM] 4. Rebalancer swaps with amountOutMin = 0 and an unvalidated directionMask
**Skill:** audit-slippage  
**Pattern:** #1 (No Slippage Parameter)  
**File:** `src/rebalance/LamboRebalanceOnUniwap.sol`  
**Lines:** 62-114  
**Function:** `rebalance / onMorphoFlashLoan / _executeBuy / _executeSell`

### Description
rebalance() is permissionless. Both OKX uniswapV3SwapTo calls pass 0 as the minimum return, and the caller-supplied directionMask is OR'd into the encoded pool word without validation, so any bits (not only the buy/sell bit) reach the OKX router. The `amountOut` argument is decoded but never used. The only protection is profit > 0 measured in WETH held by the contract.

### Vulnerable Code
```solidity
62:     function rebalance(uint256 directionMask, uint256 amountIn, uint256 amountOut) external nonReentrant {
63:         uint256 balanceBefore = IERC20(weth).balanceOf(address(this));
64:         bytes memory data = abi.encode(directionMask, amountIn, amountOut);
65:         IMorpho(morphoVault).flashLoan(weth, amountIn, data);
66:         uint256 balanceAfter = IERC20(weth).balanceOf(address(this));
67:         uint256 profit = balanceAfter - balanceBefore;
68:         require(profit > 0, "No profit made");
69:     }
70: 
71:     function onMorphoFlashLoan(uint256 assets, bytes calldata data) external {
72:         require(msg.sender == address(morphoVault), "Caller is not morphoVault");
73:         (uint256 directionMask, uint256 amountIn, uint256 amountOut) = abi.decode(data, (uint256, uint256, uint256));
74:         require(amountIn == assets, "Amount in does not match assets");
75: 
76:         uint256 _v3pool = uint256(uint160(uniswapPool)) | (directionMask);
77:         uint256[] memory pools = new uint256[](1);
78:         pools[0] = _v3pool;
79: 
80:         if (directionMask == _BUY_MASK) {
81:             _executeBuy(amountIn, pools);
82:         } else {
83:             _executeSell(amountIn, pools);
84:         }
85: 
86:         require(IERC20(weth).approve(address(morphoVault), assets), "Approve failed");
87:     }
88: 
89:     function _executeBuy(uint256 amountIn, uint256[] memory pools) internal {
90:         uint256 initialBalance = address(this).balance;
91: 
92:         // Execute buy
93:         require(IERC20(weth).approve(address(OKXTokenApprove), amountIn), "Approve failed");
94:         uint256 uniswapV3AmountOut = IDexRouter(OKXRouter).uniswapV3SwapTo(
95:             uint256(uint160(address(this))),
96:             amountIn,
97:             0,
98:             pools
99:         );
100:         VirtualToken(veth).cashOut(uniswapV3AmountOut);
101: 
```

### Impact
The rebalance leg can be sandwiched, capturing nearly all arbitrage value; arbitrary flag bits can alter OKX routing behaviour.

### Proof of Concept
```solidity
attacker moves the vETH/WETH v3 pool, calls rebalance(BUY_MASK, x, 0), swap executes with 0 min, attacker back-runs; profit check passes with 1 wei
```

### Remediation
Require directionMask in {BUY_MASK, SELL_MASK}, use the caller's amountOut as minimum return, and/or restrict rebalance to a keeper.

---

## [MEDIUM] 5. VirtualToken.cashIn mints msg.value instead of amount
**Skill:** audit-math-precision  
**Pattern:** #5 (Mismatched accounting)  
**File:** `src/VirtualToken.sol`  
**Lines:** 72-80  
**Function:** `cashIn()`

### Description
For an ERC20 underlying, cashIn pulls `amount` tokens via _transferAssetFromUser but mints msg.value (normally 0) virtual tokens. For a native underlying the two values are equal. Any ERC20-backed VirtualToken deployment loses every deposit; a whitelisted caller sending ETH with an ERC20 underlying mints unbacked tokens.

### Vulnerable Code
```solidity
72:     function cashIn(uint256 amount) external payable onlyWhiteListed {
73:         if (underlyingToken == LaunchPadUtils.NATIVE_TOKEN) {
74:             require(msg.value == amount, "Invalid ETH amount");
75:         } else {
76:             _transferAssetFromUser(amount);
77:         }
78:         _mint(msg.sender, msg.value);
79:         emit CashIn(msg.sender, msg.value);
80:     }
```

### Impact
Total loss of deposits for ERC20-backed virtual tokens; accounting mismatch between backing and supply.

### Proof of Concept
```solidity
VirtualToken v = new VirtualToken('vUSDC','vUSDC',usdc); v.addToWhiteList(me);
usdc.approve(v, 100e6); v.cashIn(100e6); assertEq(v.balanceOf(me), 0);
```

### Remediation
Mint `amount`.

---

## [LOW] 6. Router buy/sell have no deadline
**Skill:** audit-slippage  
**Pattern:** #2 (No Expiration Deadline)  
**File:** `src/LamboVEthRouter.sol`  
**Lines:** 85-99  
**Function:** `buyQuote / sellQuote`

### Description
buyQuote and sellQuote accept minReturn but no deadline, so a pending transaction can be executed much later at a price the user no longer wants.

### Vulnerable Code
```solidity
85:     function buyQuote(
86:         address quoteToken,
87:         uint256 amountXIn,
88:         uint256 minReturn
89:     ) public payable nonReentrant returns (uint256 amountYOut) {
90:         amountYOut = _buyQuote(quoteToken, amountXIn, minReturn);
91:     }
92: 
93:     function sellQuote(
94:         address quoteToken,
95:         uint256 amountYIn,
96:         uint256 minReturn
97:     ) public nonReentrant returns (uint256 amountXOut) {
98:         amountXOut = _sellQuote(quoteToken, amountYIn, minReturn);
99:     }
```

### Impact
Stale execution against the user's minReturn only.

### Proof of Concept
```solidity
tx held by validator for hours; executes once minReturn is barely met
```

### Remediation
Add a deadline parameter checked against block.timestamp.

---

## [LOW] 7. Small buys and sells pay zero fee because fees round down
**Skill:** audit-math-precision  
**Pattern:** #7 (Rounding Leaks Value From Protocol)  
**File:** `src/LamboVEthRouter.sol`  
**Lines:** 132-153  
**Function:** `_sellQuote / _buyQuote`

### Description
fee = amount * feeRate / 10000 rounds toward zero, so any trade below 100 wei (at feeRate 100) pays no fee.

### Vulnerable Code
```solidity
132:         uint256 fee = (amountXOut * feeRate) / feeDenominator;
133:         amountXOut = amountXOut - fee;
134:         require(amountXOut >= minReturn, "Insufficient output amount. MinReturn Error.");
135: 
136:         // handle amountOut
137:         (bool success, ) = msg.sender.call{value: amountXOut}("");
138:         require(success, "Transfer to User failed");
139: 
140:         // handle fee
141:         (success, ) = payable(owner()).call{value: fee}("");
142:         require(success, "Transfer to owner() failed");
143: 
144:         // Emit the swap event
145:         emit SellQuote(quoteToken, amountYIn, amountXOut);
146:     }
147: 
148:     function _buyQuote(address quoteToken, uint256 amountXIn, uint256 minReturn) internal returns (uint256 amountYOut) {
149:         require(msg.value >= amountXIn, "Insufficient msg.value");
150: 
151:         // handle fee
152:         uint256 fee = (amountXIn * feeRate) / feeDenominator;
153:         amountXIn = amountXIn - fee;
```

### Impact
Negligible per trade; fee rounding favours users.

### Proof of Concept
```solidity
buyQuote{value:99}(token,99,0) -> fee 0
```

### Remediation
Round fees up.

---

## [LOW] 8. _buyQuote keeps 1 wei of every refund and sends fees before the swap
**Skill:** audit-math-precision  
**Pattern:** #2 (Rounding)  
**File:** `src/LamboVEthRouter.sol`  
**Lines:** 148-186  
**Function:** `_buyQuote()`

### Description
The refund is msg.value - amountXIn - fee - 1, so the router keeps 1 wei whenever the user overpays, and nothing refunds it later. Separately, the owner fee is pushed with a low-level call before the swap; if owner() is a contract that rejects ETH, all buys revert.

### Vulnerable Code
```solidity
148:     function _buyQuote(address quoteToken, uint256 amountXIn, uint256 minReturn) internal returns (uint256 amountYOut) {
149:         require(msg.value >= amountXIn, "Insufficient msg.value");
150: 
151:         // handle fee
152:         uint256 fee = (amountXIn * feeRate) / feeDenominator;
153:         amountXIn = amountXIn - fee;
154:         (bool success, ) = payable(owner()).call{value: fee}("");
155:         require(success, "Transfer to Owner failed");
156: 
157:         // handle swap
158:         address pair = UniswapV2Library.pairFor(LaunchPadUtils.UNISWAP_POOL_FACTORY_, vETH, quoteToken);
159: 
160:         (uint256 reserveIn, uint256 reserveOut) = UniswapV2Library.getReserves(
161:             LaunchPadUtils.UNISWAP_POOL_FACTORY_,
162:             vETH,
163:             quoteToken
164:         );
165: 
166:         // Calculate the amount of quoteToken to be received
167:         amountYOut = UniswapV2Library.getAmountOut(amountXIn, reserveIn, reserveOut);
168:         require(amountYOut >= minReturn, "Insufficient output amount");
169: 
170:         // Transfer vETH to the pair
171:         VirtualToken(vETH).cashIn{value: amountXIn}(amountXIn);
172:         IERC20(vETH).safeTransfer(pair, amountXIn);
173: 
174:         // Perform the swap
175:         (uint256 amount0Out, uint256 amount1Out) = vETH < quoteToken
176:             ? (uint256(0), amountYOut)
177:             : (amountYOut, uint256(0));
178:         IUniswapV2Pair(pair).swap(amount0Out, amount1Out, msg.sender, new bytes(0));
179: 
180:         if (msg.value > (amountXIn + fee + 1)) {
181:             (bool success, ) = payable(msg.sender).call{value: msg.value - amountXIn - fee - 1}("");
182:             require(success, "ETH transfer failed");
183:         }
184: 
185:         emit BuyQuote(quoteToken, amountXIn, amountYOut);
186:     }
```

### Impact
Dust accumulates in the router; owner misconfiguration DoS's buys.

### Proof of Concept
```solidity
buyQuote{value:1 ether + 10}(token,1 ether,0) -> refund 9 wei
```

### Remediation
Refund msg.value - originalAmountXIn exactly; accrue fees for pull-based withdrawal.

---

## [LOW] 9. LamboToken implementation can be initialized by anyone
**Skill:** audit-state-validation  
**Pattern:** #1 (Unchecked initialization step)  
**File:** `src/LamboToken.sol`  
**Lines:** 30-42  
**Function:** `initialize()`

### Description
initialize() is public with only a totalSupply == 0 guard. The implementation contract itself is never initialized, so anyone can call it and mint the full supply on the implementation. Clones are initialized atomically by the factory, so user funds are not at risk.

### Vulnerable Code
```solidity
30:     constructor() Ownable(msg.sender) {
31:         _transferOwnership(address(0));
32:     }
33: 
34:     function initialize(string memory _name, string memory _symbol) public {
35:         require(_totalSupply == 0, "LamboToken: Already initialized");
36: 
37:         __name = _name;
38:         __symbol = _symbol;
39: 
40:         _mint(msg.sender, LaunchPadUtils.TOTAL_AMOUNT_OF_QUOTE_TOKEN);
41:         _transferOwnership(address(0));
42:     }
```

### Impact
Confusing token on the implementation address; no direct loss.

### Proof of Concept
```solidity
LamboToken(impl).initialize('fake','FAKE'); // attacker holds 1e26 impl tokens
```

### Remediation
Initialize the implementation in its constructor or restrict initialize to the factory.

---

## [LOW] 10. previewRebalance uses an on-chain quoter and raw pool balances
**Skill:** audit-oracle  
**Pattern:** #9 (Spot price)  
**File:** `src/rebalance/LamboRebalanceOnUniwap.sol`  
**Lines:** 116-166  
**Function:** `previewRebalance / _getTokenInOut`

### Description
The amount and direction are computed from current pool token balances (which include donations and uncollected fees) and the Uniswap quoter. Keepers that feed this output into rebalance act on manipulable spot data.

### Vulnerable Code
```solidity
116:     function previewRebalance()
117:         public
118:         view
119:         returns (bool result, uint256 directionMask, uint256 amountIn, uint256 amountOut)
120:     {
121:         address tokenIn;
122:         address tokenOut;
123:         (tokenIn, tokenOut, amountIn) = _getTokenInOut();
124:         (amountOut, directionMask) = _getQuoteAndDirection(tokenIn, tokenOut, amountIn);
125:         result = amountOut > amountIn;
126:     }
127: 
128:     function _getTokenBalances() internal view returns (uint256 wethBalance, uint256 vethBalance) {
129:         wethBalance = IERC20(weth).balanceOf(uniswapPool);
130:         vethBalance = IERC20(veth).balanceOf(uniswapPool);
131:     }
132: 
133:     function _getTokenInOut() internal view returns (address tokenIn, address tokenOut, uint256 amountIn) {
134:         (uint256 wethBalance, uint256 vethBalance) = _getTokenBalances();
135:         uint256 targetBalance = (wethBalance + vethBalance) / 2;
136: 
137:         if (vethBalance > targetBalance) {
138:             amountIn = vethBalance - targetBalance;
139:             tokenIn = weth;
140:             tokenOut = veth;
141:         } else {
142:             amountIn = wethBalance - targetBalance;
143:             tokenIn = veth;
144:             tokenOut = weth;
145:         }
146: 
147:         require(amountIn > 0, "amountIn must be greater than zero");
148:     }
149: 
150:     function _getQuoteAndDirection(
151:         address tokenIn,
152:         address tokenOut,
153:         uint256 amountIn
154:     ) internal view returns (uint256 amountOut, uint256 directionMask) {
155:         (amountOut, , , ) = IQuoter(quoter).quoteExactInputSingleWithPool(
```

### Impact
Off-chain keepers can be steered into unprofitable or griefed rebalances.

### Proof of Concept
```solidity
donate vETH to the pool -> previewRebalance returns a large buy amount
```

### Remediation
Compute from pool sqrtPrice / liquidity with sanity bounds; treat preview as advisory.

---

## Summary

### Critical / High Issues Requiring Immediate Attention
1. Anyone can permanently block LamboFactory by pre-creating the Uniswap pair for the next clone address (High)

### Checklist verification (always-checklist.md + per-skill checklist.md)
Reentrancy: router buy/sell carry nonReentrant and send ETH after state changes; VirtualToken.cashOut burns before sending ETH (no finding). Token compatibility: only vETH and LamboToken (standard 18-decimal ERC20s) are traded. Access control: VirtualToken mint paths gated by whiteList/validFactories; LamboFactory.createLaunchPad is open to anyone (findings on loan-cap and pair pre-creation); LamboToken.initialize is open on the implementation (Low). Two-step ownership not used (admin-only, not flagged per skill FP rules). Oracle: no Chainlink; previewRebalance relies on on-chain quoter (Low). Lending: VirtualToken loans have no repayment path in scope (repayLoan exists but nothing calls it; design, not flagged).
