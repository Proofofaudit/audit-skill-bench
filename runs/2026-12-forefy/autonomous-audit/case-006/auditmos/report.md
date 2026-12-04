# Auditmos Security Skills Audit: autonomous-audit/case-006

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-signature`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, reentrancy (no callbacks or state writes around calls), slippage, staking
**Files Analyzed:** `MetaTransferGateway.sol`, `TokenRegistry.sol`, `interfaces/IMetaTransfer.sol`

> I'm using the **audit-signature** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 1 | High: 2 | Medium: 2 | Low: 3

---

# Signature Security Audit Report

**Contract:** MetaTransferGateway, TokenRegistry, IMetaTransfer
**Skill:** `audit-signature`
**Vulnerabilities Found:** Critical: 1 | High: 2 | Medium: 1 | Low: 0

## [CRITICAL] Finding #1: executeTransfer signatures have no nonce and can be replayed until the deadline
**Pattern:** #1 - Missing Nonce Replay
**File:** `MetaTransferGateway.sol`
**Lines:** 75-91
**Function:** `executeTransfer()`

### Description
The digest is keccak256(from, to, amount, deadline) with no nonce and nothing marks a signature as used. Anyone who sees one signed transfer can submit it again and again before the deadline, moving `amount` from the signer to `to` each time (plus the relayer fee each time) until the signer's allowance or balance is exhausted.

### Vulnerable Code
```solidity
75:     function executeTransfer(
76:         address from,
77:         address to,
78:         uint256 amount,
79:         uint256 deadline,
80:         bytes calldata signature
81:     ) external {
82:         require(block.timestamp <= deadline, "expired");
83: 
84:         bytes32 digest = keccak256(abi.encodePacked(from, to, amount, deadline));
85:         address signer = digest.toEthSignedMessageHash().recover(signature);
86:         require(signer == from, "invalid signature");
87: 
88:         token.transferFrom(from, to, amount - relayerFee);
89:         token.transferFrom(from, relayerFeeRecipient, relayerFee);
90:         emit TransferExecuted(from, to, amount - relayerFee, relayerFee);
91:     }
```

### Impact
- **Attack Vector:** Direct, any relayer or observer
- **Impact Severity:** signer's whole approved balance drained
- **Funds at Risk:** up to the signer's allowance to the gateway

### Proof of Concept
```solidity
bytes memory sig = sign(alicePk, digest(alice, bob, 100e18, deadline));
gw.executeTransfer(alice, bob, 100e18, deadline, sig);
gw.executeTransfer(alice, bob, 100e18, deadline, sig); // replay succeeds
```

### Remediation
Add `nonces[from]` to the signed data, check and increment it, and store used digests.

**Gas Impact:** negligible

## [HIGH] Finding #2: executeTokenTransfer signatures omit the token and a nonce, so they replay across every allowed token
**Pattern:** #1/3 - Missing Nonce Replay, Missing Parameter
**File:** `MetaTransferGateway.sol`
**Lines:** 93-109
**Function:** `executeTokenTransfer()`

### Description
The EIP-712 struct Transfer(from,to,amount,deadline) does not include tokenAddr or a nonce. One signature authorises moving `amount` of any registry-allowed token the signer has approved, and can be repeated any number of times before the deadline.

### Vulnerable Code
```solidity
93:     function executeTokenTransfer(
94:         address tokenAddr,
95:         address from,
96:         address to,
97:         uint256 amount,
98:         uint256 deadline,
99:         bytes calldata signature
100:     ) external {
101:         if (!tokenRegistry.isAllowed(tokenAddr)) revert TokenNotAllowed();
102:         if (block.timestamp > deadline) revert Expired();
103:         bytes32 structHash = keccak256(abi.encode(TRANSFER_TYPEHASH, from, to, amount, deadline));
104:         bytes32 digest = keccak256(abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash));
105:         address signer = digest.recover(signature);
106:         if (signer != from) revert InvalidSignature();
107:         IERC20(tokenAddr).transferFrom(from, to, amount);
108:         emit TokenTransferExecuted(tokenAddr, from, to, amount);
109:     }
```

### Impact
- **Attack Vector:** Direct, any caller holding a signature
- **Impact Severity:** theft of every allowed token the signer approved, repeatedly

### Proof of Concept
```solidity
sig = sign712(alice, bob, 100, deadline);
gw.executeTokenTransfer(address(usdc), alice, bob, 100, deadline, sig);
gw.executeTokenTransfer(address(weth), alice, bob, 100, deadline, sig); // different token, same sig
gw.executeTokenTransfer(address(usdc), alice, bob, 100, deadline, sig); // replay
```

### Remediation
Use `Transfer(address token,address from,address to,uint256 amount,uint256 nonce,uint256 deadline)` and consume the nonce.

**Gas Impact:** negligible

## [HIGH] Finding #3: executeTransfer digest has no chainId or contract address, so signatures replay across chains and gateway deployments
**Pattern:** #2 - Cross Chain Replay
**File:** `MetaTransferGateway.sol`
**Lines:** 84-85
**Function:** `executeTransfer()`

### Description
executeTransfer signs a plain eth_sign hash of (from, to, amount, deadline) and ignores DOMAIN_SEPARATOR. A signature for one chain or one gateway instance is valid on every other deployment where the signer has approved the gateway.

### Vulnerable Code
```solidity
84:         bytes32 digest = keccak256(abi.encodePacked(from, to, amount, deadline));
85:         address signer = digest.toEthSignedMessageHash().recover(signature);
```

### Impact
- **Attack Vector:** Direct, replay on another chain or gateway
- **Impact Severity:** unauthorised transfers outside the intended deployment

### Proof of Concept
```solidity
// same sig submitted to gateway on chain B (or a second gateway on chain A) succeeds
```

### Remediation
Use the EIP-712 domain (chainId, verifyingContract) in executeTransfer as well.

**Gas Impact:** negligible

## [MEDIUM] Finding #4: Relayer fee and fee recipient are not signed; admin can change the fee and take any part of a signed transfer
**Pattern:** #3 - Missing Parameter
**File:** `MetaTransferGateway.sol`
**Lines:** 64-67,88-89
**Function:** `executeTransfer(), setRelayerFee()`

### Description
The fee deducted from `amount` is read from storage at execution time. The signer agreed only to `amount`, so the admin can raise relayerFee (no cap) between signing and execution, sending up to the full amount to relayerFeeRecipient instead of `to`.

### Vulnerable Code
```solidity
64:     function setRelayerFee(uint256 fee) external onlyAdmin {
65:         relayerFee = fee;
66:         emit RelayerFeeUpdated(fee);
67:     }
// ...
88:         token.transferFrom(from, to, amount - relayerFee);
89:         token.transferFrom(from, relayerFeeRecipient, relayerFee);
```

### Impact
- **Attack Vector:** admin (privileged) front-running a pending transfer
- **Impact Severity:** recipient receives less than signed, up to 0

### Proof of Concept
```solidity
vm.prank(admin); gw.setRelayerFee(99e18);
gw.executeTransfer(alice, bob, 100e18, d, sig); // bob gets 1e18, fee recipient 99e18
```

### Remediation
Include maxFee in the signed message and cap relayerFee.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All signatures include and verify nonces | FAIL | no nonce in either signed message (#1, #2) |
| 2 | Nonces properly incremented after signature consumption | FAIL | no nonce to increment |
| 3 | chain_id is included in EIP-712 domain separator | FAIL | executeTransfer digest has no chainId or verifyingContract (#3) |
| 4 | All relevant parameters are included in signed messages | FAIL | token address and relayer fee not signed (#2, #4) |
| 5 | Signatures have expiration timestamps (deadline) | PASS | deadline present |
| 6 | Deadline validation implemented (block.timestamp <= deadline) | PASS | block.timestamp <= deadline |
| 7 | ecrecover() return values are checked for address(0) | PASS | OZ ECDSA.recover reverts on address(0) |
| 8 | Using OpenZeppelin's ECDSA library to prevent malleability | PASS | OZ ECDSA used |
| 9 | Signature verification happens before state changes (CEI pattern) | PASS | verify before transfer |
| 10 | No signature reuse possible after revocation/state change | FAIL | signatures stay valid forever until deadline |

---

# State Validation Audit Report

**Contract:** MetaTransferGateway, TokenRegistry, IMetaTransfer
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 2

## [MEDIUM] Finding #5: transferFrom return values ignored
**Pattern:** #4 - Unchecked Return Values
**File:** `MetaTransferGateway.sol`
**Lines:** 88-89,107
**Function:** `executeTransfer(), executeTokenTransfer()`

### Description
Allowed tokens that return false instead of reverting make the gateway emit TransferExecuted/TokenTransferExecuted for transfers that did not happen; with executeTransfer the first leg can fail while the fee leg succeeds. Tokens without a return value (USDT) revert due to the bool interface.

### Vulnerable Code
```solidity
88:         token.transferFrom(from, to, amount - relayerFee);
89:         token.transferFrom(from, relayerFeeRecipient, relayerFee);
// ...
107:         IERC20(tokenAddr).transferFrom(from, to, amount);
```

### Impact
- **Impact Severity:** silent failures and false events for relayers and indexers

### Proof of Concept
```solidity
// token returns false: executeTokenTransfer emits event, no balance moves
```

### Remediation
Use SafeERC20.safeTransferFrom.

**Gas Impact:** negligible

## [LOW] Finding #6: TokenRegistry dailyTransferLimit is never enforced
**Pattern:** #6 - control not enforced
**File:** `TokenRegistry.sol`
**Lines:** 8,35-54
**Function:** `registerToken(), setDailyLimit()`

### Description
The registry stores a daily limit per token but MetaTransferGateway never reads it or tracks daily volume, so the limit has no effect.

### Vulnerable Code
```solidity
8:     mapping(address => uint256) public dailyTransferLimit;
// ...
35:     function registerToken(address token, uint256 dailyLimit) external onlyAdmin {
36:         if (token == address(0)) revert ZeroAddress();
37:         if (allowedTokens[token]) revert AlreadyRegistered();
38:         allowedTokens[token] = true;
39:         dailyTransferLimit[token] = dailyLimit;
40:         _tokenList.push(token);
41:         emit TokenRegistered(token, dailyLimit);
42:     }
43: 
44:     function deregisterToken(address token) external onlyAdmin {
45:         if (!allowedTokens[token]) revert NotRegistered();
46:         allowedTokens[token] = false;
47:         emit TokenDeregistered(token);
48:     }
49: 
50:     function setDailyLimit(address token, uint256 newLimit) external onlyAdmin {
51:         if (!allowedTokens[token]) revert NotRegistered();
52:         dailyTransferLimit[token] = newLimit;
```

### Impact
- **Impact Severity:** intended rate limit absent; replay findings above are uncapped

### Proof of Concept
```solidity
registry.registerToken(t, 1e18); gw.executeTokenTransfer(t, a, b, 1e30, d, sig); // passes
```

### Remediation
Track per-token daily volume in the gateway and revert above the limit.

**Gas Impact:** negligible

## [LOW] Finding #7: Re-registering a token pushes a duplicate into _tokenList
**Pattern:** #1/5 - state consistency on re-registration
**File:** `TokenRegistry.sol`
**Lines:** 35-48,60-78
**Function:** `registerToken(), getTokenCount(), getAllowedTokens()`

### Description
deregisterToken leaves the address in _tokenList; a later registerToken passes the AlreadyRegistered check and pushes it again, so getTokenCount double-counts and getAllowedTokens returns duplicates.

### Vulnerable Code
```solidity
35:     function registerToken(address token, uint256 dailyLimit) external onlyAdmin {
36:         if (token == address(0)) revert ZeroAddress();
37:         if (allowedTokens[token]) revert AlreadyRegistered();
38:         allowedTokens[token] = true;
39:         dailyTransferLimit[token] = dailyLimit;
40:         _tokenList.push(token);
41:         emit TokenRegistered(token, dailyLimit);
42:     }
43: 
44:     function deregisterToken(address token) external onlyAdmin {
45:         if (!allowedTokens[token]) revert NotRegistered();
46:         allowedTokens[token] = false;
47:         emit TokenDeregistered(token);
48:     }
// ...
60:     function getTokenCount() external view returns (uint256 count) {
61:         for (uint256 i = 0; i < _tokenList.length; i++) {
62:             if (allowedTokens[_tokenList[i]]) count++;
63:         }
64:     }
65: 
66:     function getAllowedTokens() external view returns (address[] memory active) {
67:         uint256 count;
68:         for (uint256 i = 0; i < _tokenList.length; i++) {
69:             if (allowedTokens[_tokenList[i]]) count++;
70:         }
71:         active = new address[](count);
72:         uint256 idx;
73:         for (uint256 i = 0; i < _tokenList.length; i++) {
74:             if (allowedTokens[_tokenList[i]]) {
75:                 active[idx++] = _tokenList[i];
76:             }
77:         }
```

### Impact
- **Impact Severity:** wrong view data, unbounded list growth

### Proof of Concept
```solidity
r.registerToken(t,1); r.deregisterToken(t); r.registerToken(t,1); assertEq(r.getTokenCount(), 2);
```

### Remediation
Only push when the token was never listed, or swap-and-pop on deregister.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | amount < relayerFee underflows (#7) |
| 4 | Return values from all function calls are checked | FAIL | transferFrom returns ignored (#6) |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | setters onlyAdmin |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** MetaTransferGateway, TokenRegistry, IMetaTransfer
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #8: Flat 1e16 relayer fee underflows small transfers and ignores token decimals
**Pattern:** #9 - Decimal Assumption Errors
**File:** `MetaTransferGateway.sol`
**Lines:** 19,88-89
**Function:** `executeTransfer()`

### Description
`amount - relayerFee` reverts for any amount below 1e16, and the fee is a fixed 1e16 base units, i.e. 0.01 of an 18-decimal token but 1e10 whole units of a 6-decimal token.

### Vulnerable Code
```solidity
19:     uint256 public relayerFee = 1e16;
// ...
88:         token.transferFrom(from, to, amount - relayerFee);
89:         token.transferFrom(from, relayerFeeRecipient, relayerFee);
```

### Impact
- **Impact Severity:** small transfers impossible; fee wrong for non-18-decimal tokens

### Proof of Concept
```solidity
vm.expectRevert(); gw.executeTransfer(a, b, 1e15, d, sig);
```

### Remediation
Require amount > fee with a clear error and set the fee in the token's decimals.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | N/A |  |
| 2 | Checks for rounding to zero with appropriate reverts | N/A |  |
| 3 | Token amounts scaled to common precision before calculations | FAIL | flat 1e16 fee regardless of token decimals (#7) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | N/A |  |
| 8 | Decimal assumptions documented and validated | FAIL | fee assumes 18 decimals |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
1. [Critical] executeTransfer signatures have no nonce and can be replayed until the deadline (MetaTransferGateway.sol:75-91)
2. [High] executeTokenTransfer signatures omit the token and a nonce, so they replay across every allowed token (MetaTransferGateway.sol:93-109)
3. [High] executeTransfer digest has no chainId or contract address, so signatures replay across chains and gateway deployments (MetaTransferGateway.sol:84-85)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Critical | audit-signature | executeTransfer signatures have no nonce and can be replayed until the deadline | MetaTransferGateway.sol:75-91 |
| 2 | High | audit-signature | executeTokenTransfer signatures omit the token and a nonce, so they replay across every allowed token | MetaTransferGateway.sol:93-109 |
| 3 | High | audit-signature | executeTransfer digest has no chainId or contract address, so signatures replay across chains and gateway deployments | MetaTransferGateway.sol:84-85 |
| 4 | Medium | audit-signature | Relayer fee and fee recipient are not signed; admin can change the fee and take any part of a signed transfer | MetaTransferGateway.sol:64-67,88-89 |
| 5 | Medium | audit-state-validation | transferFrom return values ignored | MetaTransferGateway.sol:88-89,107 |
| 6 | Low | audit-state-validation | TokenRegistry dailyTransferLimit is never enforced | TokenRegistry.sol:8,35-54 |
| 7 | Low | audit-state-validation | Re-registering a token pushes a duplicate into _tokenList | TokenRegistry.sol:35-48,60-78 |
| 8 | Low | audit-math-precision | Flat 1e16 relayer fee underflows small transfers and ignores token decimals | MetaTransferGateway.sol:19,88-89 |
