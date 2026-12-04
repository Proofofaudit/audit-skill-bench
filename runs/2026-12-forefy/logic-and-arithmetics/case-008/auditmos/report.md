# Auditmos Security Skills Audit: logic-and-arithmetics/case-008

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-slippage`, `audit-signature`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (nonReentrant everywhere), staking
**Files Analyzed:** `DEXRouter.sol`, `interfaces/IDEX.sol`

> I'm using the **audit-slippage** skill to analyze this contract...
> I'm using the **audit-signature** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 0 | High: 2 | Medium: 1 | Low: 3

---

# Slippage Protection Audit Report

**Contract:** DEXRouter, IDEX
**Skill:** `audit-slippage`
**Vulnerabilities Found:** Critical: 0 | High: 2 | Medium: 0 | Low: 0

## [HIGH] Finding #1: swapWithPermit deadline check is inverted: swaps only execute after the deadline
**Pattern:** #9 - Block.timestamp / deadline validation
**File:** `DEXRouter.sol`
**Lines:** 97
**Function:** `swapWithPermit()`

### Description
swapWithPermit requires `block.timestamp >= deadline` instead of `<=`. Transactions submitted before their deadline revert, and any transaction held past its deadline (by a validator or after mempool delay) executes, which is the opposite of the protection a deadline gives.

### Vulnerable Code
```solidity
97:         require(block.timestamp >= deadline, "not ready");
```

### Impact
- **Impact:** deadline protection reversed; normal use reverts

### Proof of Concept
```solidity
vm.expectRevert("not ready"); router.swapWithPermit(1e18, 0, path, me, block.timestamp + 60);
router.swapWithPermit(1e18, 0, path, me, block.timestamp - 1); // succeeds after expiry
```

### Remediation
`require(block.timestamp <= deadline, "expired");`

**Gas Impact:** negligible

## [HIGH] Finding #2: Swap functions do not swap: amountOut is a fixed fraction of amountIn and the path and pairs are ignored
**Pattern:** #3/6 - Incorrect slippage calculation
**File:** `DEXRouter.sol`
**Lines:** 74-88,90-102,104-124
**Function:** `swapExactTokensForTokens(), swapWithPermit(), swapWithPermitAndSig()`

### Description
amountOut is computed as amountIn * (1 - fee) (or * 97/100) without reserves, and no pair is called. swapExactTokensForTokens and swapWithPermit move no tokens at all yet emit SwapExecuted; swapWithPermitAndSig sends amountOut of tokenIn back to `to`, so the user pays a fee and receives the same token. amountOutMin is checked against this synthetic number, so slippage protection protects nothing.

### Vulnerable Code
```solidity
74:     function swapExactTokensForTokens(
75:         uint256 amountIn,
76:         uint256 amountOutMin,
77:         address[] calldata path,
78:         address to,
79:         uint256 deadline
80:     ) external override nonReentrant returns (uint256 amountOut) {
81:         require(deadline >= block.timestamp, "expired");
82:         if (path.length < 2) revert InvalidPath();
83:         amountOut = amountIn * (10_000 - feeBps) / 10_000;
84:         if (amountOut < amountOutMin) revert SlippageExceeded();
85:         uint256 fee = amountIn - amountOut;
86:         accumulatedFees += fee;
87:         emit SwapExecuted(path[0], path[path.length - 1], amountIn, amountOut, to);
88:     }
// ...
90:     function swapWithPermit(
91:         uint256 amountIn,
92:         uint256 amountOutMin,
93:         address[] calldata path,
94:         address to,
95:         uint256 deadline
96:     ) external override nonReentrant returns (uint256 amountOut) {
97:         require(block.timestamp >= deadline, "not ready");
98:         if (path.length < 2) revert InvalidPath();
99:         amountOut = amountIn * 97 / 100;
100:         require(amountOut >= amountOutMin, "slippage");
101:         emit SwapExecuted(path[0], path[path.length - 1], amountIn, amountOut, to);
102:     }
// ...
104:     function swapWithPermitAndSig(
105:         address tokenIn,
106:         uint256 amountIn,
107:         uint256 amountOutMin,
108:         address[] calldata path,
109:         address to,
110:         uint256 swapDeadline,
111:         uint256 permitDeadline,
112:         uint8 v,
113:         bytes32 r,
114:         bytes32 s
115:     ) external nonReentrant returns (uint256 amountOut) {
116:         require(block.timestamp <= swapDeadline, "expired");
117:         if (path.length < 2) revert InvalidPath();
118:         IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s);
119:         if (!IERC20Permit(tokenIn).transferFrom(msg.sender, address(this), amountIn)) revert TransferFailed();
120:         amountOut = amountIn * (10_000 - feeBps) / 10_000;
121:         if (amountOut < amountOutMin) revert SlippageExceeded();
```

### Impact
- **Impact:** users lose the fee for no swap; integrators trusting SwapExecuted/return values are misled

### Proof of Concept
```solidity
router.swapWithPermitAndSig(usdc, 1000e6, 0, [usdc, weth], me, ...); // me receives 997e6 USDC, no WETH
```

### Remediation
Route through registered pairs with reserve-based getAmountOut and transfer the output token.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | User can specify minTokensOut for all swaps | PASS | amountOutMin present |
| 2 | User can specify deadline for time-sensitive operations | FAIL | swapWithPermit deadline check inverted (#1) |
| 3 | Slippage calculated correctly (not modified) | FAIL | amountOut is a fixed fraction of amountIn, not a swap result (#2) |
| 4 | Slippage precision matches output token | FAIL | output token decimals ignored; out paid in tokenIn (#2) |
| 5 | Hard-coded slippage can be overridden by users | FAIL | swapWithPermit hardcodes 3% (#6) |
| 6 | Slippage checked on final output amount | PASS |  |
| 7 | Slippage calculated off-chain, not on-chain | N/A |  |
| 8 | Fee tiers not hardcoded (allow multiple options) | N/A |  |
| 9 | Proper deadline validation (not block.timestamp) | FAIL | deadline semantics inverted in swapWithPermit (#1) |

---

# Signature Security Audit Report

**Contract:** DEXRouter, IDEX
**Skill:** `audit-signature`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #3: Permit is called unconditionally, so a front-run permit makes the swap revert
**Pattern:** #permit front-running
**File:** `DEXRouter.sol`
**Lines:** 118
**Function:** `swapWithPermitAndSig()`

### Description
Anyone who sees the transaction can submit the same permit signature to the token first; the router's permit call then reverts (nonce used) and the user's swap fails.

### Vulnerable Code
```solidity
118:         IERC20Permit(tokenIn).permit(msg.sender, address(this), amountIn, permitDeadline, v, r, s);
```

### Impact
- **Impact:** griefing DoS of permit swaps

### Proof of Concept
```solidity
token.permit(user, router, amt, dl, v, r, s); // front-run -> router call reverts
```

### Remediation
Wrap permit in try/catch and continue if the allowance is sufficient.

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
| 9 | Signature verification happens before state changes (CEI pattern) | FAIL | permit not wrapped: front-run permit makes swap revert (#5) |
| 10 | No signature reuse possible after revocation/state change | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** DEXRouter, IDEX
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #4: Fee rounds down to zero for small amounts
**Pattern:** #7 - Rounding Leaks Value
**File:** `DEXRouter.sol`
**Lines:** 83,120
**Function:** `swapExactTokensForTokens(), swapWithPermitAndSig()`

### Description
`amountIn * (10000 - feeBps) / 10000` rounds the output up in the user's favour; amounts below 10000/feeBps pay no fee.

### Vulnerable Code
```solidity
83:         amountOut = amountIn * (10_000 - feeBps) / 10_000;
// ...
120:         amountOut = amountIn * (10_000 - feeBps) / 10_000;
```

### Impact
- **Loss Magnitude:** dust

### Proof of Concept
```solidity
// feeBps 30: amountIn 333 -> fee 0
```

### Remediation
Round the fee up.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | fee rounds in user's favour |
| 3 | Token amounts scaled to common precision before calculations | FAIL | single fee counter for all tokens (#3) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | fee rounded down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | FAIL | path ignored, tokenIn paid as output (#2) |

---

# State Validation Audit Report

**Contract:** DEXRouter, IDEX
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #5: accumulatedFees can be inflated by anyone and is shared across all tokens
**Pattern:** #5/6 - state inconsistency, missing control
**File:** `DEXRouter.sol`
**Lines:** 85-86,138-143
**Function:** `swapExactTokensForTokens(), collectFees()`

### Description
swapExactTokensForTokens moves no tokens but adds `amountIn - amountOut` to accumulatedFees, so anyone inflates the counter for free. collectFees then transfers that number of units of whatever token the owner chooses, so the counter has no relation to any token's real fees; swapWithPermitAndSig's real fees are never added.

### Vulnerable Code
```solidity
85:         uint256 fee = amountIn - amountOut;
86:         accumulatedFees += fee;
// ...
138:     function collectFees(address token) external onlyOwner {
139:         uint256 fees = accumulatedFees;
140:         accumulatedFees = 0;
141:         if (!IERC20(token).transfer(owner, fees)) revert TransferFailed();
142:         emit FeesCollected(fees);
143:     }
```

### Impact
- **Impact:** fee accounting meaningless; collectFees reverts or sweeps other tokens held by the router

### Proof of Concept
```solidity
router.swapExactTokensForTokens(1e30, 0, path, me, block.timestamp); // accumulatedFees += 3e27 with no tokens
```

### Remediation
Track fees per token, only when tokens are actually received.

**Gas Impact:** negligible

## [LOW] Finding #6: Constructor fee is unbounded; feeBps > 10000 bricks swaps
**Pattern:** #3 - validation
**File:** `DEXRouter.sol`
**Lines:** 69-72
**Function:** `constructor()`

### Description
setFeeBps caps at 1000 but the constructor accepts any value; above 10000 every swap underflows. Deployer-only, Low.

### Vulnerable Code
```solidity
69:     constructor(uint256 _feeBps) {
70:         owner = msg.sender;
71:         feeBps = _feeBps;
72:     }
```

### Impact
- **Impact:** misdeployment

### Proof of Concept
```solidity
new DEXRouter(20000); // swaps revert
```

### Remediation
Apply the same cap in the constructor.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | FAIL | path content not validated (#2) |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | tokenIn not checked against path[0] |
| 4 | Return values from all function calls are checked | PASS | transfer results checked |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | fees accounted without tokens (#3) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | admin functions restricted |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [High] swapWithPermit deadline check is inverted: swaps only execute after the deadline (DEXRouter.sol:97)
2. [High] Swap functions do not swap: amountOut is a fixed fraction of amountIn and the path and pairs are ignored (DEXRouter.sol:74-88,90-102,104-124)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | High | audit-slippage | swapWithPermit deadline check is inverted: swaps only execute after the deadline | DEXRouter.sol:97 |
| 2 | High | audit-slippage | Swap functions do not swap: amountOut is a fixed fraction of amountIn and the path and pairs are ignored | DEXRouter.sol:74-88,90-102,104-124 |
| 3 | Low | audit-signature | Permit is called unconditionally, so a front-run permit makes the swap revert | DEXRouter.sol:118 |
| 4 | Low | audit-math-precision | Fee rounds down to zero for small amounts | DEXRouter.sol:83,120 |
| 5 | Medium | audit-state-validation | accumulatedFees can be inflated by anyone and is shared across all tokens | DEXRouter.sol:85-86,138-143 |
| 6 | Low | audit-state-validation | Constructor fee is unbounded; feeBps > 10000 bricks swaps | DEXRouter.sol:69-72 |
