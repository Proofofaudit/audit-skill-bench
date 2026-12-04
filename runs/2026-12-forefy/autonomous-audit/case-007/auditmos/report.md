# Auditmos Security Skills Audit: autonomous-audit/case-007

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-auction`, `audit-reentrancy`, `audit-state-validation`, `audit-math-precision`
**Skills not triggered (no matching code patterns):** clm, lending, liquidation*, oracle, signature, slippage, staking
**Files Analyzed:** `AuctionFactory.sol`, `DutchAuction.sol`, `interfaces/IAuction.sol`

> I'm using the **audit-auction** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...

**Overall:** Critical: 0 | High: 2 | Medium: 2 | Low: 4

---

# Auction Manipulation Security Audit Report

**Contract:** AuctionFactory, DutchAuction, IAuction
**Skill:** `audit-auction`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 2

## [LOW] Finding #1: No minimum auction duration
**Pattern:** #3 - Insufficient Auction Length Validation
**File:** `AuctionFactory.sol`
**Lines:** 45
**Function:** `createAuction()`

### Description
Only `duration > 0` is required. A 1-second auction drops to reservePrice immediately, removing price discovery. Only the seller's own sale is affected, so Low.

### Vulnerable Code
```solidity
45:         require(duration > 0, "zero duration");
```

### Impact
- **Impact:** no price discovery; seller misconfiguration

### Proof of Concept
```solidity
factory.createAuction(t, 10e18, 1e18, 1, 1000e18); // reserve price next block
```

### Remediation
Enforce a minimum duration such as 1 hour.

**Gas Impact:** negligible

## [LOW] Finding #2: Factory accepts any token and seller address without validation of the auction parameters versus token supply
**Pattern:** #proceeds handling
**File:** `AuctionFactory.sol`
**Lines:** 36-59
**Function:** `createAuction()`

### Description
isAuction marks every factory deployment as legitimate although the factory never checks the auction is funded. Integrators that trust isAuction to mean a real sale are misled.

### Vulnerable Code
```solidity
36:     function createAuction(
37:         address token,
38:         uint256 startPrice,
39:         uint256 reservePrice,
40:         uint256 duration,
41:         uint256 tokensForSale
42:     ) external returns (address auction) {
43:         if (token == address(0)) revert ZeroAddress();
44:         require(startPrice >= reservePrice, "start below reserve");
45:         require(duration > 0, "zero duration");
46:         require(tokensForSale > 0, "zero tokens");
47:         DutchAuction newAuction = new DutchAuction(
48:             token,
49:             msg.sender,
50:             startPrice,
51:             reservePrice,
52:             duration,
53:             tokensForSale
```

### Impact
- **Impact:** fake auctions appear legitimate

### Proof of Concept
```solidity
factory.createAuction(anyToken, 1, 0, 1, 1e30); assertTrue(factory.isAuction(a));
```

### Remediation
Fund the auction in createAuction before registering it.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **No self-bidding:** Borrower/owner cannot bid on own auction or reset timer | N/A | no timer reset on bids |
| 2 | **Sequencer check:** Sequencer uptime validated before auction start on L2 chains | N/A | no L2 sequencer dependency |
| 3 | **Minimum length:** Auction length has enforced minimum (e.g., 1 hour) | FAIL | only duration > 0 is required (#7) |
| 4 | **Correct timestamp comparison:** Auction end check uses >= not > (no off-by-one) | PASS | currentPrice uses >= for end |

---

# Reentrancy Security Audit Report

**Contract:** AuctionFactory, DutchAuction, IAuction
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 0 | Low: 0

## [HIGH] Finding #3: buy refunds excess ETH before updating tokensSold, so re-entrant buys oversell the auction
**Pattern:** #2/3 - State Update After External Call
**File:** `DutchAuction.sol`
**Lines:** 58-71
**Function:** `buy()`

### Description
buy checks `tokensSold + tokenAmount <= tokensForSale`, then sends the excess ETH to msg.sender with a raw call, and only afterwards increments tokensSold. A buyer contract re-enters buy from its receive() and each nested call passes the cap check against the old tokensSold. Total sales exceed tokensForSale, which takes tokens the seller did not offer (any extra balance in the auction) and leaves tokensSold > tokensForSale, so remainingTokens and recoverUnsoldTokens revert on underflow.

### Vulnerable Code
```solidity
58:     function buy(uint256 tokenAmount) external payable {
59:         require(tokensSold + tokenAmount <= tokensForSale, "sold out");
60:         uint256 price = currentPrice();
61:         uint256 cost = (tokenAmount * price) / 1e18;
62:         require(msg.value >= cost, "underpaid");
63:         uint256 excess = msg.value - cost;
64:         if (excess > 0) {
65:             (bool ok,) = msg.sender.call{value: excess}("");
66:             require(ok, "refund failed");
67:         }
68:         tokensSold += tokenAmount;
69:         token.transfer(msg.sender, tokenAmount);
70:         emit TokensPurchased(msg.sender, tokenAmount, cost, excess);
71:     }
```

### Impact
- **Attack Vector:** Direct, any buyer contract that overpays by 1 wei
- **Impact Severity:** oversell beyond tokensForSale; seller's unsold-token recovery bricked
- **Funds at Risk:** any tokens in the auction above tokensForSale - tokensSold

### Proof of Concept
```solidity
contract Reenter { DutchAuction a; uint n;
  function go() external payable { a.buy{value: cost(a.tokensForSale()) + 1}(a.tokensForSale()); }
  receive() external payable { if (n++ == 0) a.buy{value: cost(a.tokensForSale()) + 1}(a.tokensForSale()); }
}
// tokensSold == 2 * tokensForSale; a.remainingTokens() reverts
```

### Remediation
Update tokensSold before the refund (CEI) and add nonReentrant.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | FAIL | buy refunds ETH before updating tokensSold (#1) |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | FAIL | no nonReentrant on buy |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | PASS | token transfer after state |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | FAIL | buy re-entered from refund callback |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | FAIL | remainingTokens stale during callback |

---

# State Validation Audit Report

**Contract:** AuctionFactory, DutchAuction, IAuction
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 1

## [HIGH] Finding #4: Auction is never funded and token.transfer is unchecked, so buyers can pay and receive nothing
**Pattern:** #4 - Unchecked Return Values
**File:** `DutchAuction.sol`
**Lines:** 58-71
**Function:** `buy()`

### Description
AuctionFactory.createAuction deploys the auction without transferring tokensForSale into it, and buy does not check the contract's token balance or the boolean returned by token.transfer. If the seller never funds the auction (or funds less), buyers' ETH is kept and, with tokens that return false on failure, their purchase silently delivers no tokens. The seller can then withdrawProceeds.

### Vulnerable Code
```solidity
58:     function buy(uint256 tokenAmount) external payable {
59:         require(tokensSold + tokenAmount <= tokensForSale, "sold out");
60:         uint256 price = currentPrice();
61:         uint256 cost = (tokenAmount * price) / 1e18;
62:         require(msg.value >= cost, "underpaid");
63:         uint256 excess = msg.value - cost;
64:         if (excess > 0) {
65:             (bool ok,) = msg.sender.call{value: excess}("");
66:             require(ok, "refund failed");
67:         }
68:         tokensSold += tokenAmount;
69:         token.transfer(msg.sender, tokenAmount);
70:         emit TokensPurchased(msg.sender, tokenAmount, cost, excess);
71:     }
```

### Impact
- **Attack Vector:** Direct, by a seller who creates an unfunded auction
- **Impact Severity:** buyers lose 100% of ETH paid

### Proof of Concept
```solidity
address a = factory.createAuction(address(falseToken), 1e18, 1e17, 1 days, 1000e18); // no tokens sent
vm.prank(buyer); DutchAuction(payable(a)).buy{value: 1e18}(1e18); // succeeds, buyer gets 0 tokens
vm.prank(seller); DutchAuction(payable(a)).withdrawProceeds(); // seller takes 1 ETH
```

### Remediation
Pull tokensForSale from the seller in createAuction (transferFrom to the new auction) and use SafeERC20.

**Gas Impact:** negligible

## [MEDIUM] Finding #5: Sales continue after the end and after recoverUnsoldTokens, which also records nothing
**Pattern:** #8/5 - state not updated, auction not closed
**File:** `DutchAuction.sol`
**Lines:** 58-59,81-89
**Function:** `buy(), recoverUnsoldTokens()`

### Description
buy has no end-time check (isFinished and `settled` are never used), so it keeps selling at reservePrice forever. recoverUnsoldTokens sends `tokensForSale - tokensSold` to the seller without updating tokensSold or setting settled, so after recovery buy still accepts payment for tokens that are gone (see #2), and the seller can call recover again whenever the contract holds tokens.

### Vulnerable Code
```solidity
58:     function buy(uint256 tokenAmount) external payable {
59:         require(tokensSold + tokenAmount <= tokensForSale, "sold out");
// ...
81:     function recoverUnsoldTokens() external {
82:         if (msg.sender != seller) revert NotSeller();
83:         require(block.timestamp >= startTime + duration, "auction active");
84:         uint256 unsold = tokensForSale - tokensSold;
85:         if (unsold > 0) {
86:             token.transfer(seller, unsold);
87:             emit UnsoldTokensRecovered(seller, unsold);
88:         }
89:     }
```

### Impact
- **Impact Severity:** buyers pay for already-recovered tokens; auction never closes

### Proof of Concept
```solidity
vm.warp(end); vm.prank(seller); a.recoverUnsoldTokens();
vm.prank(buyer); a.buy{value: cost}(amt); // accepted after recovery
```

### Remediation
Revert buy when finished; in recoverUnsoldTokens set settled = true and tokensSold = tokensForSale.

**Gas Impact:** negligible

## [LOW] Finding #6: AuctionFactory does not compile: DutchAuction is not imported
**Pattern:** #3 - compilation
**File:** `AuctionFactory.sol`
**Lines:** 1-8,47
**Function:** `createAuction()`

### Description
AuctionFactory.sol uses `new DutchAuction(...)` but does not import DutchAuction.sol (only a DutchAuctionLike interface is declared), so solc fails with an undeclared identifier error and the factory cannot be deployed.

### Vulnerable Code
```solidity
1: // SPDX-License-Identifier: MIT
2: pragma solidity ^0.8.0;
3: 
4: interface IERC20 {
5:     function transfer(address to, uint256 amount) external returns (bool);
6:     function transferFrom(address from, address to, uint256 amount) external returns (bool);
7:     function balanceOf(address account) external view returns (uint256);
8: }
// ...
47:         DutchAuction newAuction = new DutchAuction(
```

### Impact
- **Impact Severity:** deployment blocked

### Proof of Concept
```solidity
forge build // Error (7920): Identifier not found or not unique: DutchAuction
```

### Remediation
Add `import {DutchAuction} from "./DutchAuction.sol";` (and drop the duplicate IERC20).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | auction never funded on creation (#2) |
| 2 | Functions validate array lengths > 0 before processing | N/A |  |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | buy(0) and buys after end accepted (#3) |
| 4 | Return values from all function calls are checked | FAIL | token.transfer return ignored (#2) |
| 5 | State transitions are atomic and cannot be partially completed | FAIL | recoverUnsoldTokens does not record recovery (#3) |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | PASS | seller-only functions check seller |
| 9 | State variables updated before external calls (CEI pattern) | FAIL | #1 |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

# Mathematical Precision Audit Report

**Contract:** AuctionFactory, DutchAuction, IAuction
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #7: Purchase cost rounds down, so small buys are free
**Pattern:** #2/7 - Rounding Down To Zero, Rounding Leaks Value
**File:** `DutchAuction.sol`
**Lines:** 61
**Function:** `buy()`

### Description
`cost = tokenAmount * price / 1e18` rounds down. Any tokenAmount with tokenAmount * price < 1e18 costs 0 wei, and every purchase underpays by up to 1 wei. With low prices, repeated small buys obtain tokens for free.

### Vulnerable Code
```solidity
61:         uint256 cost = (tokenAmount * price) / 1e18;
```

### Impact
- **Loss Magnitude:** up to 100% for tokenAmount < 1e18 / price
- **Exploitability:** any buyer, limited by gas

### Proof of Concept
```solidity
// price = 1e9 wei per token -> buy(1e9 - 1) costs 0
a.buy{value: 0}(1e9 - 1);
```

### Remediation
Round cost up (mulDiv Ceil) and require cost > 0.

**Gas Impact:** negligible

## [LOW] Finding #8: Cost formula hardcodes 18 token decimals
**Pattern:** #9 - Decimal Assumption Errors
**File:** `DutchAuction.sol`
**Lines:** 61
**Function:** `buy()`

### Description
Price is treated as wei per 1e18 token units. For tokens with 6 or 8 decimals, the same startPrice sells whole tokens 1e12 or 1e10 times cheaper than intended.

### Vulnerable Code
```solidity
61:         uint256 cost = (tokenAmount * price) / 1e18;
```

### Impact
- **Loss Magnitude:** seller undersells non-18-decimal tokens by orders of magnitude

### Proof of Concept
```solidity
// USDC auction, price 1e18: buy(1e6) (1 USDC) costs 1e6 wei
```

### Remediation
Scale by 10**token.decimals().

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | cost rounds down to 0 (#4) |
| 3 | Token amounts scaled to common precision before calculations | FAIL | hardcoded 1e18 (#5) |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | cost rounds in buyer's favour |
| 8 | Decimal assumptions documented and validated | FAIL | 18-decimal assumption |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
3. [High] buy refunds excess ETH before updating tokensSold, so re-entrant buys oversell the auction (DutchAuction.sol:58-71)
4. [High] Auction is never funded and token.transfer is unchecked, so buyers can pay and receive nothing (DutchAuction.sol:58-71)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Low | audit-auction | No minimum auction duration | AuctionFactory.sol:45 |
| 2 | Low | audit-auction | Factory accepts any token and seller address without validation of the auction parameters versus token supply | AuctionFactory.sol:36-59 |
| 3 | High | audit-reentrancy | buy refunds excess ETH before updating tokensSold, so re-entrant buys oversell the auction | DutchAuction.sol:58-71 |
| 4 | High | audit-state-validation | Auction is never funded and token.transfer is unchecked, so buyers can pay and receive nothing | DutchAuction.sol:58-71 |
| 5 | Medium | audit-state-validation | Sales continue after the end and after recoverUnsoldTokens, which also records nothing | DutchAuction.sol:58-59,81-89 |
| 6 | Low | audit-state-validation | AuctionFactory does not compile: DutchAuction is not imported | AuctionFactory.sol:1-8,47 |
| 7 | Medium | audit-math-precision | Purchase cost rounds down, so small buys are free | DutchAuction.sol:61 |
| 8 | Low | audit-math-precision | Cost formula hardcodes 18 token decimals | DutchAuction.sol:61 |
