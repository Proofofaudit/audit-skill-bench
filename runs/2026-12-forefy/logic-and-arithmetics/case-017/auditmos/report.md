# Auditmos Security Skills Audit: logic-and-arithmetics/case-017

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-slippage`, `audit-signature`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant on all swaps), staking
**Files Analyzed:** `PermitSwapRouter.sol`, `interfaces/ISwapRouter.sol`

> I'm using the **audit-slippage** skill to analyze this contract...
> I'm using the **audit-signature** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 0 | High: 0 | Medium: 3 | Low: 3

---

# Slippage Protection Audit Report

**Contract:** PermitSwapRouter, ISwapRouter
**Skill:** `audit-slippage`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | User can specify minTokensOut for all swaps | PASS | minAmountOut on every swap |
| 2 | User can specify deadline for time-sensitive operations | PASS | deadlines on every swap |
| 3 | Slippage calculated correctly (not modified) | PASS |  |
| 4 | Slippage precision matches output token | N/A |  |
| 5 | Hard-coded slippage can be overridden by users | N/A |  |
| 6 | Slippage checked on final output amount | PASS | multi-hop checks final output |
| 7 | Slippage calculated off-chain, not on-chain | N/A |  |
| 8 | Fee tiers not hardcoded (allow multiple options) | N/A |  |
| 9 | Proper deadline validation (not block.timestamp) | PASS | user-supplied deadline |

---

# Signature Security Audit Report

**Contract:** PermitSwapRouter, ISwapRouter
**Skill:** `audit-signature`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #1: Permit is called unconditionally, so a front-run permit makes the swap revert
**Pattern:** #permit front-running
**File:** `PermitSwapRouter.sol`
**Lines:** 81
**Function:** `swapWithPermit()`

### Description
Anyone can submit the user's permit signature to the token first; the router's permit then reverts on the used nonce and the swap fails.

### Vulnerable Code
```solidity
81:         IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s);
```

### Impact
- **Impact:** griefing DoS

### Proof of Concept
```solidity
token.permit(user, router, amt, dl, v, r, s); // front-run
```

### Remediation
try/catch the permit and continue when the allowance is already sufficient.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All signatures include and verify nonces | PASS | token permit nonces |
| 2 | Nonces properly incremented after signature consumption | PASS |  |
| 3 | chain_id is included in EIP-712 domain separator | PASS |  |
| 4 | All relevant parameters are included in signed messages | PASS |  |
| 5 | Signatures have expiration timestamps (deadline) | PASS | permitDeadline |
| 6 | Deadline validation implemented (block.timestamp <= deadline) | N/A |  |
| 7 | ecrecover() return values are checked for address(0) | N/A |  |
| 8 | Using OpenZeppelin's ECDSA library to prevent malleability | N/A |  |
| 9 | Signature verification happens before state changes (CEI pattern) | FAIL | permit not wrapped: front-run makes swap revert (#5) |
| 10 | No signature reuse possible after revocation/state change | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** PermitSwapRouter, ISwapRouter
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #2: swapWithPermit and multiHopSwap charge no protocol fee
**Pattern:** #2 - fee bypass
**File:** `PermitSwapRouter.sol`
**Lines:** 69-86,105-122
**Function:** `swapWithPermit(), multiHopSwap()`

### Description
Only swapExact deducts feeBps. Users route the same swap through swapWithPermit or a two-element multiHopSwap path and pay no fee, so protocol fee revenue is optional.

### Vulnerable Code
```solidity
69:     function swapWithPermit(
70:         address tokenIn,
71:         address tokenOut,
72:         uint256 amountIn,
73:         uint256 minAmountOut,
74:         uint256 swapDeadline,
75:         uint256 permitDeadline,
76:         uint8 v,
77:         bytes32 r,
78:         bytes32 s
79:     ) external override nonReentrant returns (uint256 amountOut) {
80:         require(block.timestamp <= swapDeadline, "swap expired");
81:         IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s);
82:         IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn);
83:         amountOut = dex.swap(tokenIn, tokenOut, amountIn, minAmountOut, msg.sender);
84:         if (amountOut < minAmountOut) revert SlippageExceeded();
85:         emit SwapExecuted(msg.sender, tokenIn, tokenOut, amountIn, amountOut);
86:     }
// ...
105:     function multiHopSwap(
106:         address[] calldata path,
107:         uint256 amountIn,
108:         uint256 minAmountOut,
109:         uint256 deadline
110:     ) external nonReentrant returns (uint256 amountOut) {
111:         if (block.timestamp > deadline) revert SwapExpired();
112:         if (path.length < 2) revert InvalidPath();
113:         if (!IERC20Permit(path[0]).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
114:         uint256 currentAmount = amountIn;
115:         for (uint256 i = 0; i < path.length - 1; i++) {
116:             address recipient = i == path.length - 2 ? msg.sender : address(this);
117:             currentAmount = dex.swap(path[i], path[i + 1], currentAmount, 0, recipient);
118:         }
119:         amountOut = currentAmount;
120:         if (amountOut < minAmountOut) revert SlippageExceeded();
121:         emit MultiHopSwapExecuted(msg.sender, path, amountIn, amountOut);
122:     }
```

### Impact
- **Loss Magnitude:** 100% of protocol fees avoidable

### Proof of Concept
```solidity
router.multiHopSwap([tokenIn, tokenOut], amt, min, dl); // same swap as swapExact, fee 0
```

### Remediation
Apply the fee in every swap path.

**Gas Impact:** negligible

## [LOW] Finding #3: Fee rounds down to zero for small swaps; constructor fee unbounded
**Pattern:** #2/7 - Rounding Down To Zero
**File:** `PermitSwapRouter.sol`
**Lines:** 63-67,97
**Function:** `constructor(), swapExact()`

### Description
`amountIn * feeBps / 10000` is 0 for small amounts. The constructor does not apply the 300 bps cap that setFeeBps enforces; a value above 10000 makes swapExact underflow.

### Vulnerable Code
```solidity
63:     constructor(address _dex, uint256 _feeBps) {
64:         dex = IDex(_dex);
65:         owner = msg.sender;
66:         feeBps = _feeBps;
67:     }
// ...
97:         uint256 fee = amountIn * feeBps / 10_000;
```

### Impact
- **Loss Magnitude:** dust; misdeployment risk

### Proof of Concept
```solidity
new PermitSwapRouter(dex, 20000); // swapExact reverts
```

### Remediation
Round fees up; cap in the constructor.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | fee rounds to 0 for small swaps (#6) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | one fee counter for all tokens (#2) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | fee rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** PermitSwapRouter, ISwapRouter
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 2 | Low: 1

## [MEDIUM] Finding #4: accumulatedFees is a single counter for all tokens; collectFees pays it in any token
**Pattern:** #5 - state inconsistency
**File:** `PermitSwapRouter.sol`
**Lines:** 97-98,128-133
**Function:** `swapExact(), collectFees()`

### Description
Fees from different tokenIn values are summed into one number. collectFees(token) transfers that number of units of the chosen token and resets the counter, so the owner either sweeps the wrong token (including any user tokens stuck in the router) or the call reverts and fees in other tokens become unclaimable.

### Vulnerable Code
```solidity
97:         uint256 fee = amountIn * feeBps / 10_000;
98:         accumulatedFees += fee;
// ...
128:     function collectFees(address token) external onlyOwner {
129:         uint256 fees = accumulatedFees;
130:         accumulatedFees = 0;
131:         if (!IERC20Permit(token).transfer(owner, fees)) revert TransferFailed();
132:         emit FeesCollected(token, fees);
133:     }
```

### Impact
- **Impact Severity:** fee accounting wrong across tokens; fees stuck or wrong token swept

### Proof of Concept
```solidity
// 1e6 USDC fee + 1e15 WETH fee -> accumulatedFees = 1e15+1e6; collectFees(USDC) reverts
```

### Remediation
mapping(address => uint256) accumulatedFees per token.

**Gas Impact:** negligible

## [MEDIUM] Finding #5: Router never approves the DEX to pull its tokens
**Pattern:** #4 - approvals / return values
**File:** `PermitSwapRouter.sol`
**Lines:** 82-83,96-100,113-117
**Function:** `swapWithPermit(), swapExact(), multiHopSwap()`

### Description
The router receives tokenIn and then calls dex.swap, but never approves the DEX. If the DEX pulls input with transferFrom from the caller (the usual router pattern), every swap reverts; if it expects tokens to be pre-sent, nothing transfers them. Either way the integration as written does not move input to the DEX.

### Vulnerable Code
```solidity
82:         IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn);
83:         amountOut = dex.swap(tokenIn, tokenOut, amountIn, minAmountOut, msg.sender);
// ...
96:         if (!IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
97:         uint256 fee = amountIn * feeBps / 10_000;
98:         accumulatedFees += fee;
99:         uint256 amountInAfterFee = amountIn - fee;
100:         amountOut = dex.swap(tokenIn, tokenOut, amountInAfterFee, minAmountOut, msg.sender);
// ...
113:         if (!IERC20Permit(path[0]).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
114:         uint256 currentAmount = amountIn;
115:         for (uint256 i = 0; i < path.length - 1; i++) {
116:             address recipient = i == path.length - 2 ? msg.sender : address(this);
117:             currentAmount = dex.swap(path[i], path[i + 1], currentAmount, 0, recipient);
```

### Impact
- **Impact Severity:** all swaps DoS (depending on IDex semantics)

### Proof of Concept
```solidity
// IDex.swap does transferFrom(msg.sender=router, ...) -> reverts: insufficient allowance
```

### Remediation
forceApprove(dex, amount) before each swap (or transfer to the pair first, per the DEX's interface).

**Gas Impact:** negligible

## [LOW] Finding #6: swapWithPermit ignores the transferFrom result
**Pattern:** #4 - Unchecked Return Values
**File:** `PermitSwapRouter.sol`
**Lines:** 82
**Function:** `swapWithPermit()`

### Description
Unlike the other swap functions, swapWithPermit does not check the boolean from transferFrom; with a false-returning token the router swaps using its own balance (e.g. accumulated fees) on the user's behalf.

### Vulnerable Code
```solidity
82:         IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn);
```

### Impact
- **Impact Severity:** router funds used for a user's swap

### Proof of Concept
```solidity
// false-returning tokenIn: swap proceeds using fees held by the router
```

### Remediation
Check the return value or use SafeERC20.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | FAIL | tokenIn == tokenOut accepted |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | fee only applied on one path (#1) |
| 4 | Return values from all function calls are checked | FAIL | swapWithPermit transferFrom unchecked (#4) |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | fee counter not per token (#2) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | owner functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
None at Critical/High.

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Low | audit-signature | Permit is called unconditionally, so a front-run permit makes the swap revert | PermitSwapRouter.sol:81 |
| 2 | Medium | audit-math-precision | swapWithPermit and multiHopSwap charge no protocol fee | PermitSwapRouter.sol:69-86,105-122 |
| 3 | Low | audit-math-precision | Fee rounds down to zero for small swaps; constructor fee unbounded | PermitSwapRouter.sol:63-67,97 |
| 4 | Medium | audit-state-validation | accumulatedFees is a single counter for all tokens; collectFees pays it in any token | PermitSwapRouter.sol:97-98,128-133 |
| 5 | Medium | audit-state-validation | Router never approves the DEX to pull its tokens | PermitSwapRouter.sol:82-83,96-100,113-117 |
| 6 | Low | audit-state-validation | swapWithPermit ignores the transferFrom result | PermitSwapRouter.sol:82 |
