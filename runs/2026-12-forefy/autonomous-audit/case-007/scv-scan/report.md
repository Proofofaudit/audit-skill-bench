# scv-scan report: autonomous-audit case-007

Scope: `src/AuctionFactory.sol`, `src/DutchAuction.sol`, `src/interfaces/IAuction.sol` (pragma ^0.8.0).

### Reentrancy in buy: refund sent before tokensSold is updated

**File:** `DutchAuction.sol` L58-L71
**Severity:** High

**Description:** `buy` checks `tokensSold + tokenAmount <= tokensForSale`, then refunds the excess ETH to `msg.sender` with a full-gas `.call` before it increases `tokensSold`. There is no reentrancy guard. A buyer contract overpays by 1 wei and re-enters `buy` from `receive()` while `tokensSold` is stale, so each nested call passes the sold-out check. The attacker can buy more than `tokensForSale`, taking any extra tokens the auction holds, and `tokensSold > tokensForSale` then makes `recoverUnsoldTokens` and `remainingTokens` revert on underflow.

**Code:**
```solidity
require(tokensSold + tokenAmount <= tokensForSale, "sold out");
...
(bool ok,) = msg.sender.call{value: excess}("");
require(ok, "refund failed");
tokensSold += tokenAmount;
token.transfer(msg.sender, tokenAmount);
```

**Recommendation:** Update `tokensSold` and transfer tokens before refunding (checks-effects-interactions), and add `nonReentrant`.

### Lack of Precision: cost rounds down to zero for small purchases

**File:** `DutchAuction.sol` L60-L61
**Severity:** Medium

**Description:** `cost = tokenAmount * price / 1e18` rounds down. Whenever `tokenAmount * price < 1e18` the cost is 0, and any purchase underpays by up to 1 wei of rounding. A buyer can split a purchase into many small `buy` calls and pay nothing (or much less), limited only by gas.

**Code:**
```solidity
uint256 cost = (tokenAmount * price) / 1e18;
require(msg.value >= cost, "underpaid");
```

**Recommendation:** Round up (`Math.mulDiv(tokenAmount, price, 1e18, Math.Rounding.Ceil)`) and require `cost > 0`.

### Unchecked ERC20 Return Values and unfunded auctions

**File:** `DutchAuction.sol` L69, L86; `AuctionFactory.sol` L36-L59
**Severity:** Medium

**Description:** `createAuction` never moves the seller's tokens into the auction, and the auction never checks that it holds `tokensForSale`. Token `transfer` results are ignored. With a token that returns `false`, or an auction the seller did not fund, buyers pay ETH and receive nothing while the seller can still `withdrawProceeds`. USDT-style tokens with no return value revert.

**Code:**
```solidity
tokensSold += tokenAmount;
token.transfer(msg.sender, tokenAmount);
```

**Recommendation:** Pull `tokensForSale` from the seller in `createAuction` (`safeTransferFrom`) and use `SafeERC20` for all transfers.

### Missing import: AuctionFactory does not compile

**File:** `AuctionFactory.sol` L47
**Severity:** Low

**Description:** `AuctionFactory` deploys `new DutchAuction(...)` but does not import `DutchAuction.sol` (it only declares `DutchAuctionLike`), so the factory fails to compile (undeclared identifier) and cannot be deployed as written.

**Recommendation:** Add `import {DutchAuction} from "./DutchAuction.sol";` and remove the duplicate `IERC20` declaration.

## Discarded candidates

- Timestamp dependence in `currentPrice`: the price decays linearly over `duration`, so validator drift of a few seconds moves the price only slightly.
- `withdrawProceeds` before the end: restricted to the seller, who receives payments by design.
- Forced ETH via `receive`/selfdestruct: the code uses no strict balance equality.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 1     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 0     |
