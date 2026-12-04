# Auditmos Security Skills Audit: autonomous-audit/case-010

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-reentrancy`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** auction, clm, lending, liquidation*, oracle, signature (Merkle proof only, no signatures), slippage, staking
**Files Analyzed:** `MintPass.sol`, `NFTMinter.sol`, `interfaces/INFTMinter.sol`

> I'm using the **audit-reentrancy** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 0 | Medium: 1 | Low: 4

---

# Reentrancy Security Audit Report

**Contract:** MintPass, NFTMinter, INFTMinter
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #1: _safeMint callback runs mid-loop without nonReentrant
**Pattern:** #1 - Token Transfer Reentrancy
**File:** `NFTMinter.sol`
**Lines:** 94-96
**Function:** `_mintChecked()`

### Description
Each _safeMint calls onERC721Received on contract recipients while the minting loop is in progress. Counters are updated before the loop, so caps and supply cannot be bypassed today, but the callback can re-enter publicMint/whitelistMint and observe ids not yet minted (totalMinted already advanced), and any later state added after the loop would be exposed.

### Vulnerable Code
```solidity
94:         for (uint256 i = 0; i < amount; i++) {
95:             _safeMint(msg.sender, startId + i);
96:         }
```

### Impact
- **Impact Severity:** no direct loss; inconsistent state visible during callback

### Proof of Concept
```solidity
// recipient contract re-enters publicMint from onERC721Received; tokens startId+1.. not yet owned while totalMinted counts them
```

### Remediation
Add nonReentrant to the mint functions.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | counters updated before _safeMint |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | FAIL | no nonReentrant around _safeMint callbacks (#4) |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | FAIL | onERC721Received callback during loop (#4) |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS | mintedCount/totalMinted already updated |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

# State Validation Audit Report

**Contract:** MintPass, NFTMinter, INFTMinter
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 3

## [LOW] Finding #2: Minter can mint unlimited passes and burn any holder's passes without allowance
**Pattern:** #6 - Missing Access Control (privileged scope)
**File:** `MintPass.sol`
**Lines:** 38-44
**Function:** `mintTo(), burnFrom()`

### Description
mintTo has no cap and burnFrom burns from any address without approval. A compromised or malicious minter inflates supply, devaluing bought passes, or burns users' paid passes. Privileged role, so Low per the skill's admin rule.

### Vulnerable Code
```solidity
38:     function mintTo(address to, uint256 amount) external onlyMinter {
39:         _mint(to, amount);
40:     }
41: 
42:     function burnFrom(address from, uint256 amount) external onlyMinter {
43:         _burn(from, amount);
44:     }
```

### Impact
- **Impact Severity:** paid passes destroyed or devalued by the minter

### Proof of Concept
```solidity
vm.prank(minter); pass.burnFrom(buyer, pass.balanceOf(buyer));
```

### Remediation
Require allowance (`_spendAllowance`) in burnFrom and cap mintTo.

**Gas Impact:** negligible

## [LOW] Finding #3: MAX_PER_WALLET is per address and shared across phases, so it is bypassed with extra wallets and limits whitelist users
**Pattern:** #3 - validation bypass
**File:** `NFTMinter.sol`
**Lines:** 86-91
**Function:** `_mintChecked()`

### Description
Public mint caps mintedCount[msg.sender] only, so one actor mints the supply from many addresses. The same counter is shared with the whitelist phase, so whitelisted users who minted 5 in public cannot use their allocation, and NFTs transferred away do not free the cap.

### Vulnerable Code
```solidity
86:     function _mintChecked(uint256 amount) internal {
87:         if (amount == 0) revert ZeroAmount();
88:         if (totalMinted + amount > MAX_SUPPLY) revert ExceedsSupply();
89:         if (mintedCount[msg.sender] + amount > MAX_PER_WALLET) revert ExceedsWalletCap();
90:         if (msg.value != PRICE * amount) revert WrongPayment();
91:         mintedCount[msg.sender] += amount;
```

### Impact
- **Impact Severity:** fair-launch cap ineffective against sybils

### Proof of Concept
```solidity
for (i; i < 2000; i++) { Sybil s = new Sybil(); s.mint{value: 0.25 ether}(minter, 5); }
```

### Remediation
Accept as a design limit or use a signed/whitelisted allocation per phase.

**Gas Impact:** negligible

## [LOW] Finding #4: Whitelist root and sale phases can change at any time; reveal accepts an empty URI
**Pattern:** #8 - phase management
**File:** `NFTMinter.sol`
**Lines:** 46-70
**Function:** `setWhitelistRoot(), setPublicSaleOpen(), reveal()`

### Description
The owner can replace whitelistRoot during an open whitelist sale, run both phases at once with the same price, and reveal with an empty or wrong baseURI, which is one-shot and permanent (revealed cannot be undone). Owner-only, Low.

### Vulnerable Code
```solidity
46:     function setWhitelistRoot(bytes32 root) external onlyOwner {
47:         whitelistRoot = root;
48:     }
49: 
50:     function setPublicSaleOpen(bool open) external onlyOwner {
51:         publicSaleOpen = open;
52:         emit SalePhaseChanged("public", open);
53:     }
54: 
55:     function setWhitelistSaleOpen(bool open) external onlyOwner {
56:         whitelistSaleOpen = open;
57:         emit SalePhaseChanged("whitelist", open);
58:     }
59: 
60:     function setRoyalty(address receiver, uint96 feeBps) external onlyOwner {
61:         _setDefaultRoyalty(receiver, feeBps);
62:         emit RoyaltyConfigured(receiver, feeBps);
63:     }
```

### Impact
- **Impact Severity:** metadata permanently broken on a mistaken reveal

### Proof of Concept
```solidity
nft.reveal(""); // tokenURI now returns "<id>.json" forever
```

### Remediation
Require non-empty baseURI; allow URI updates until frozen.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | N/A |  |
| 2 | Functions validate array lengths > 0 before processing | PASS | amount 0 rejected |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | per-wallet cap trivially bypassed (#3) |
| 4 | Return values from all function calls are checked | PASS | withdraw checks call result |
| 5 | State transitions are atomic and cannot be partially completed | PASS |  |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | MintPass minter can mint unlimited passes (#2) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** MintPass, NFTMinter, INFTMinter
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 0

## [MEDIUM] Finding #5: MintPass.purchase mints amount * 1e18 while mintTo and burnFrom use raw units
**Pattern:** #5 - Mismatched Precision Scaling
**File:** `MintPass.sol`
**Lines:** 31-44
**Function:** `purchase(), mintTo(), burnFrom()`

### Description
purchase charges PASS_PRICE per whole pass and mints `amount * 1e18` base units, but mintTo and burnFrom take raw base units. A consumer that burns `1` per pass (or mints `1` per granted pass) is off by 1e18: burning 1 wei of PASS redeems a pass that cost 0.01 ETH, so one purchased pass covers 1e18 redemptions; or a granted pass is worth 1e-18 of a bought one.

### Vulnerable Code
```solidity
31:     function purchase(uint256 amount) external payable {
32:         uint256 expected = PASS_PRICE * amount;
33:         if (msg.value != expected) revert WrongPayment(expected, msg.value);
34:         _mint(msg.sender, amount * 1e18);
35:         emit PassPurchased(msg.sender, amount);
36:     }
37: 
38:     function mintTo(address to, uint256 amount) external onlyMinter {
39:         _mint(to, amount);
40:     }
41: 
42:     function burnFrom(address from, uint256 amount) external onlyMinter {
43:         _burn(from, amount);
44:     }
```

### Impact
- **Loss Magnitude:** up to 1e18x mispricing of passes between the buy path and the minter path
- **Exploitability:** any buyer, if the minter redeems in raw units

### Proof of Concept
```solidity
pass.purchase{value: 0.01 ether}(1); // balance 1e18
// minter redeems one pass with burnFrom(user, 1) -> user can redeem 1e18 times
```

### Remediation
Use one unit convention: mint `amount` with decimals() = 0, or scale mintTo/burnFrom by 1e18.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | N/A |  |
| 2 | Checks for rounding to zero with appropriate reverts | N/A |  |
| 3 | Token amounts scaled to common precision before calculations | FAIL | purchase mints amount*1e18, mintTo/burnFrom raw units (#1) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | FAIL | inconsistent scaling between MintPass functions (#1) |
| 7 | Protocol fees round up, user amounts round down | N/A |  |
| 8 | Decimal assumptions documented and validated | FAIL | decimal convention undocumented |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
None at Critical/High.

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Low | audit-reentrancy | _safeMint callback runs mid-loop without nonReentrant | NFTMinter.sol:94-96 |
| 2 | Low | audit-state-validation | Minter can mint unlimited passes and burn any holder's passes without allowance | MintPass.sol:38-44 |
| 3 | Low | audit-state-validation | MAX_PER_WALLET is per address and shared across phases, so it is bypassed with extra wallets and limits whitelist users | NFTMinter.sol:86-91 |
| 4 | Low | audit-state-validation | Whitelist root and sale phases can change at any time; reveal accepts an empty URI | NFTMinter.sol:46-70 |
| 5 | Medium | audit-math-precision | MintPass.purchase mints amount * 1e18 while mintTo and burnFrom use raw units | MintPass.sol:31-44 |
