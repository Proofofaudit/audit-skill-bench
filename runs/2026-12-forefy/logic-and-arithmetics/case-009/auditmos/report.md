# Auditmos Security Skills Audit: logic-and-arithmetics/case-009

**Request:** "Complete security audit" of `src/` (README: triggers all relevant skills).
**Skills triggered by code patterns:** `audit-auction`, `audit-reentrancy`, `audit-math-precision`, `audit-state-validation`
**Skills not triggered (no matching code patterns):** clm, lending, liquidation*, oracle, signature, slippage, staking
**Files Analyzed:** `AuctionHouse.sol`, `interfaces/INFTAuction.sol`

> I'm using the **audit-auction** skill to analyze this contract...
> I'm using the **audit-reentrancy** skill to analyze this contract...
> I'm using the **audit-math-precision** skill to analyze this contract...
> I'm using the **audit-state-validation** skill to analyze this contract...

**Overall:** Critical: 0 | High: 1 | Medium: 2 | Low: 3

---

# Auction Manipulation Security Audit Report

**Contract:** AuctionHouse, INFTAuction
**Skill:** `audit-auction`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 1 | Low: 1

## [MEDIUM] Finding #1: No bid-time extension, so auctions can be sniped in the last block
**Pattern:** #anti-sniping / timing
**File:** `AuctionHouse.sol`
**Lines:** 88-103
**Function:** `bid()`

### Description
endTime is fixed at creation; a bid in the final second cannot be answered, which favours bots and depresses prices for sellers.

### Vulnerable Code
```solidity
88:     function bid(uint256 auctionId) external payable override nonReentrant {
89:         Auction storage a = auctions[auctionId];
90:         if (block.timestamp >= a.endTime) revert AuctionEnded();
91:         if (a.highestBid == 0) {
92:             if (msg.value < a.reservePrice) revert BelowReserve();
93:         } else {
94:             uint256 minBid = a.highestBid + (a.highestBid * MIN_BID_INCREMENT_BPS / BASIS_POINTS);
95:             if (msg.value < minBid) revert BelowMinIncrement();
96:         }
97:         pendingReturns[a.highestBidder] += a.highestBid;
98:         _bidders[auctionId].push(msg.sender);
99:         _bidAmounts[auctionId].push(msg.value);
100:         a.highestBidder = msg.sender;
101:         a.highestBid = msg.value;
102:         emit BidPlaced(auctionId, msg.sender, msg.value);
103:     }
```

### Impact
- **Direct Impact:** lower sale prices

### Proof of Concept
```solidity
vm.warp(endTime - 1); house.bid{value: minBid}(id); // wins, no time to respond
```

### Remediation
Extend endTime when a bid arrives within the last N minutes.

**Gas Impact:** negligible

## [LOW] Finding #2: No minimum duration; duration 0 creates an already-ended auction
**Pattern:** #3 - Insufficient Auction Length Validation
**File:** `AuctionHouse.sol`
**Lines:** 73-79
**Function:** `createAuctionWithParams()`

### Description
duration is unvalidated. A 0 or 1-second auction gives no time for competitive bidding; ids are also first-come, so anyone can squat on an id.

### Vulnerable Code
```solidity
73:         if (auctions[auctionId].endTime != 0) revert AuctionExists();
74:         if (royaltyBps > MAX_ROYALTY_BPS) revert InvalidRoyalty();
75:         auctions[auctionId] = Auction({
76:             creator: msg.sender,
77:             highestBidder: address(0),
78:             highestBid: 0,
79:             endTime: block.timestamp + duration,
```

### Impact
- **Impact:** no price discovery; id squatting

### Proof of Concept
```solidity
house.createAuction(7, 0); // ended immediately
```

### Remediation
Enforce a minimum duration and derive ids from (nft, tokenId).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **No self-bidding:** Borrower/owner cannot bid on own auction or reset timer | PASS | bidding does not reset the timer |
| 2 | **Sequencer check:** Sequencer uptime validated before auction start on L2 chains | N/A | no L2 dependency |
| 3 | **Minimum length:** Auction length has enforced minimum (e.g., 1 hour) | FAIL | duration 0 accepted (#5) |
| 4 | **Correct timestamp comparison:** Auction end check uses >= not > (no off-by-one) | PASS | bid uses >= endTime, settle uses < endTime |

---

# Reentrancy Security Audit Report

**Contract:** AuctionHouse, INFTAuction
**Skill:** `audit-reentrancy`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 0

No findings for this skill's patterns.

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | **CEI pattern:** State changes before external calls (Checks-Effects-Interactions) | PASS | pendingReturns zeroed before call |
| 2 | **NonReentrant modifiers:** Applied to all state-changing functions with external calls | PASS | nonReentrant on bid/withdraw/settle |
| 3 | **Token assumptions:** No assumptions about token transfer behavior (assume callbacks possible) | N/A |  |
| 4 | **Cross-function analysis:** Shared state variables protected across all functions | PASS |  |
| 5 | **Read-only safety:** View functions return consistent values during reentrancy or document limitations | PASS |  |

---

# Mathematical Precision Audit Report

**Contract:** AuctionHouse, INFTAuction
**Skill:** `audit-math-precision`
**Vulnerabilities Found:** Critical: 0 | High: 0 | Medium: 0 | Low: 1

## [LOW] Finding #3: Minimum bid increment rounds to zero and zero-value bids are accepted when reserve is 0
**Pattern:** #2 - Rounding Down To Zero
**File:** `AuctionHouse.sol`
**Lines:** 91-96
**Function:** `bid()`

### Description
For highestBid < 20 wei the 5% increment is 0, so equal bids outbid the leader. With reservePrice 0, a 0-wei bid keeps highestBid at 0 and every later 0-wei bid replaces the highest bidder.

### Vulnerable Code
```solidity
91:         if (a.highestBid == 0) {
92:             if (msg.value < a.reservePrice) revert BelowReserve();
93:         } else {
94:             uint256 minBid = a.highestBid + (a.highestBid * MIN_BID_INCREMENT_BPS / BASIS_POINTS);
95:             if (msg.value < minBid) revert BelowMinIncrement();
96:         }
```

### Impact
- **Loss Magnitude:** dust; leader can be displaced for free in low-value auctions

### Proof of Concept
```solidity
house.bid{value: 0}(id); vm.prank(b2); house.bid{value: 0}(id); // b2 now leader
```

### Remediation
Require msg.value > 0 and round the increment up (min 1 wei).

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | Multiplication always performed before division | PASS |  |
| 2 | Checks for rounding to zero with appropriate reverts | FAIL | min increment rounds to 0 for small bids (#4) |
| 3 | Token amounts scaled to common precision before calculations | N/A |  |
| 4 | No double-scaling of already scaled values | N/A |  |
| 5 | Consistent precision scaling across all modules | N/A |  |
| 6 | SafeCast used for all downcasting operations | N/A |  |
| 7 | Protocol fees round up, user amounts round down | FAIL | royalty rounds down |
| 8 | Decimal assumptions documented and validated | N/A |  |
| 9 | Interest calculations use correct time units | N/A |  |
| 10 | Token pair directions consistent across calculations | N/A |  |

---

# State Validation Audit Report

**Contract:** AuctionHouse, INFTAuction
**Skill:** `audit-state-validation`
**Vulnerabilities Found:** Critical: 0 | High: 1 | Medium: 1 | Low: 1

## [HIGH] Finding #4: Auctions escrow no NFT; winners pay and receive nothing
**Pattern:** #1/6 - multi-step process not verified
**File:** `AuctionHouse.sol`
**Lines:** 62-86,114-135
**Function:** `createAuctionWithParams(), settle()`

### Description
createAuction takes only an id and duration; no NFT (or any asset) is transferred to the contract, and settle only pays the creator. Anyone can create an auction under any unused id, collect the winning bid, and the winner gets no asset. Nothing on-chain binds the auction to a token.

### Vulnerable Code
```solidity
62:     function createAuction(uint256 auctionId, uint256 duration) external override {
63:         createAuctionWithParams(auctionId, duration, 0, 0, address(0));
64:     }
65: 
66:     function createAuctionWithParams(
67:         uint256 auctionId,
68:         uint256 duration,
69:         uint256 reservePrice,
70:         uint256 royaltyBps,
71:         address royaltyRecipient
72:     ) public {
73:         if (auctions[auctionId].endTime != 0) revert AuctionExists();
74:         if (royaltyBps > MAX_ROYALTY_BPS) revert InvalidRoyalty();
75:         auctions[auctionId] = Auction({
76:             creator: msg.sender,
77:             highestBidder: address(0),
78:             highestBid: 0,
79:             endTime: block.timestamp + duration,
// ...
114:     function settle(uint256 auctionId) external override nonReentrant {
115:         Auction storage a = auctions[auctionId];
116:         if (block.timestamp < a.endTime) revert AuctionNotEnded();
117:         if (a.settled) revert AlreadySettled();
118:         a.settled = true;
119:         if (a.highestBidder == address(0)) {
120:             emit AuctionSettled(auctionId, address(0), 0);
121:             return;
122:         }
123:         if (a.royaltyRecipient != address(0) && a.royaltyBps > 0) {
124:             uint256 royalty = a.highestBid * a.royaltyBps / BASIS_POINTS;
125:             uint256 proceeds = a.highestBid - royalty;
126:             (bool rok,) = a.royaltyRecipient.call{value: royalty}("");
127:             if (!rok) revert TransferFailed();
128:             (bool cok,) = a.creator.call{value: proceeds}("");
129:             if (!cok) revert TransferFailed();
130:         } else {
131:             (bool ok,) = a.creator.call{value: a.highestBid}("");
```

### Impact
- **Attack Vector:** Direct, any creator
- **Impact Severity:** winning bidder loses 100% of the bid

### Proof of Concept
```solidity
vm.prank(scammer); house.createAuction(1, 1 days);
vm.prank(bidder); house.bid{value: 10 ether}(1);
vm.warp(+1 days); house.settle(1); // scammer +10 ETH, bidder gets nothing
```

### Remediation
Escrow the NFT (nft, tokenId) in createAuction and transfer it to the winner in settle (or back to the creator if unsold).

**Gas Impact:** negligible

## [MEDIUM] Finding #5: settle pushes ETH to creator and royalty recipient; a reverting receiver locks the winning bid forever
**Pattern:** #4 - push payment DoS
**File:** `AuctionHouse.sol`
**Lines:** 123-133
**Function:** `settle()`

### Description
If the creator or royaltyRecipient is a contract that rejects ETH, settle always reverts. The highest bidder's funds stay in the contract with no refund path, since only outbid amounts go to pendingReturns.

### Vulnerable Code
```solidity
123:         if (a.royaltyRecipient != address(0) && a.royaltyBps > 0) {
124:             uint256 royalty = a.highestBid * a.royaltyBps / BASIS_POINTS;
125:             uint256 proceeds = a.highestBid - royalty;
126:             (bool rok,) = a.royaltyRecipient.call{value: royalty}("");
127:             if (!rok) revert TransferFailed();
128:             (bool cok,) = a.creator.call{value: proceeds}("");
129:             if (!cok) revert TransferFailed();
130:         } else {
131:             (bool ok,) = a.creator.call{value: a.highestBid}("");
132:             if (!ok) revert TransferFailed();
133:         }
```

### Impact
- **Impact Severity:** winning bid locked permanently

### Proof of Concept
```solidity
// creator = contract with reverting receive(); bid; warp; vm.expectRevert(); house.settle(id);
```

### Remediation
Credit pendingReturns for creator and royalty recipient instead of pushing ETH.

**Gas Impact:** negligible

## [LOW] Finding #6: Bid history arrays grow without bound
**Pattern:** #7 - unbounded arrays
**File:** `AuctionHouse.sol`
**Lines:** 98-99,137-140
**Function:** `bid(), getBidHistory()`

### Description
Every bid pushes to _bidders/_bidAmounts; getBidHistory returns them all and can run out of gas for heavily bid auctions. View only.

### Vulnerable Code
```solidity
98:         _bidders[auctionId].push(msg.sender);
99:         _bidAmounts[auctionId].push(msg.value);
// ...
137:     function getBidHistory(uint256 auctionId) external view returns (address[] memory bidders, uint256[] memory amounts) {
138:         bidders = _bidders[auctionId];
139:         amounts = _bidAmounts[auctionId];
140:     }
```

### Impact
- **Impact:** view DoS

### Proof of Concept
```solidity
// 10k bids -> getBidHistory exceeds gas limit
```

### Remediation
Paginate or emit events only.

**Gas Impact:** negligible

## Checklist Results

| # | Item | Result | Note |
|---|---|---|---|
| 1 | All multi-step processes verify previous steps were initiated | FAIL | auction created without escrowing any asset (#1) |
| 2 | Functions validate array lengths > 0 before processing | FAIL | zero bids accepted when reserve is 0 (#4) |
| 3 | All function inputs are validated for edge cases (matching inputs, zero values) | FAIL | duration/reserve unvalidated |
| 4 | Return values from all function calls are checked | PASS | call results checked |
| 5 | State transitions are atomic and cannot be partially completed | PASS | settled set before payouts |
| 6 | ID existence is verified before use | N/A |  |
| 7 | Array parameters have matching length validation | N/A |  |
| 8 | Access control modifiers on all administrative functions | FAIL | anyone creates auctions on any id (#1) |
| 9 | State variables updated before external calls (CEI pattern) | PASS |  |
| 10 | Pause mechanisms synchronized (repayment pause → liquidation pause) | N/A |  |
| 11 | Grace periods implemented after unpause events | N/A |  |

---

## Summary

### Critical Issues Requiring Immediate Attention
4. [High] Auctions escrow no NFT; winners pay and receive nothing (AuctionHouse.sol:62-86,114-135)

### All findings

| # | Severity | Skill | Title | Location |
|---|---|---|---|---|
| 1 | Medium | audit-auction | No bid-time extension, so auctions can be sniped in the last block | AuctionHouse.sol:88-103 |
| 2 | Low | audit-auction | No minimum duration; duration 0 creates an already-ended auction | AuctionHouse.sol:73-79 |
| 3 | Low | audit-math-precision | Minimum bid increment rounds to zero and zero-value bids are accepted when reserve is 0 | AuctionHouse.sol:91-96 |
| 4 | High | audit-state-validation | Auctions escrow no NFT; winners pay and receive nothing | AuctionHouse.sol:62-86,114-135 |
| 5 | Medium | audit-state-validation | settle pushes ETH to creator and royalty recipient; a reverting receiver locks the winning bid forever | AuctionHouse.sol:123-133 |
| 6 | Low | audit-state-validation | Bid history arrays grow without bound | AuctionHouse.sol:98-99,137-140 |
