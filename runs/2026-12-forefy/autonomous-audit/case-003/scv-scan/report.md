# scv-scan report: autonomous-audit case-003

Scope: `src/BondMarket.sol`, `src/BondToken.sol`, `src/interfaces/IBondMarket.sol` (pragma ^0.8.0, OpenZeppelin ERC20/Ownable).

### Requirement Violation: discountBps is not bounded

**File:** `BondMarket.sol` L55-L71, L73-L84
**Severity:** Medium

**Description:** `createMarket` validates `price` and `capacity` but not `discountBps`. With `discountBps == 10000` the effective price is 0 and anyone can mint the whole capacity for free; with `discountBps > 10000` the expression `10000 - m.discountBps` reverts on underflow, so `purchase` and `effectivePrice` are permanently bricked for that market.

**Code:**
```solidity
uint256 ep = m.price * (10000 - m.discountBps) / 10000;
require(msg.value >= ep * amount, "insufficient payment");
```

**Recommendation:** `require(discountBps < 10000, "bad discount")` in `createMarket`.

### Lack of Precision: per-unit price rounded down before multiplying by amount

**File:** `BondMarket.sol` L78-L79
**Severity:** Medium

**Description:** The discounted unit price is divided by 10000 first and only then multiplied by `amount`. The truncation is applied per unit and multiplied by the purchase size, so buyers underpay by up to `amount - 1` wei per purchase in aggregate, and when `price * (10000 - discountBps) < 10000` (small unit prices, for example 1-9999 wei with any discount) `ep` truncates to 0 and bonds are minted for free.

**Code:**
```solidity
uint256 ep = m.price * (10000 - m.discountBps) / 10000;
require(msg.value >= ep * amount, "insufficient payment");
```

**Recommendation:** Multiply first and round up in the protocol's favour: `uint256 cost = Math.mulDiv(m.price * amount, 10000 - m.discountBps, 10000, Math.Rounding.Ceil); require(cost > 0 && msg.value >= cost);`.

### Unused Variables (missing logic): bonds are never redeemable

**File:** `BondToken.sol` L10, L15, L40-L43; `BondMarket.sol` L86-L103
**Severity:** Medium

**Description:** `redeemable`, `setRedeemable` and the `NotRedeemable` error are never used by any redemption path, and `BondToken`'s owner is the `BondMarket` contract (it deploys the token), which has no function to call `setRedeemable` or `burn`. All purchase ETH is withdrawable by the issuer through `withdraw`, while bond holders have no way to redeem their tokens, so the buyers' ETH is not backed by any claim enforced on-chain.

**Code:**
```solidity
bool public redeemable;
function setRedeemable(bool status) external onlyOwner { ... }
```

**Recommendation:** Implement the redemption flow (escrow proceeds or a maturity payout and a `redeem` that burns bonds), or remove the dead state so the trust model is explicit.

### Excess msg.value is kept instead of refunded

**File:** `BondMarket.sol` L79-L81
**Severity:** Low

**Description:** `purchase` accepts any `msg.value >= ep * amount` and credits the full `msg.value` to the issuer's proceeds. Overpayment is never refunded to the buyer.

**Code:**
```solidity
require(msg.value >= ep * amount, "insufficient payment");
m.proceeds += msg.value;
```

**Recommendation:** Require exact payment or refund `msg.value - cost`.

### Insufficient Access Control: removed issuers keep control of their markets

**File:** `BondMarket.sol` L50-L53, L86-L103
**Severity:** Low

**Description:** `removeIssuer` only stops new markets. A de-authorized issuer's existing markets stay open for sales and the issuer can still `settleMarket` and `withdraw` all proceeds; the admin has no way to stop or settle them.

**Code:**
```solidity
function removeIssuer(address issuer) external onlyAdmin {
    authorizedIssuers[issuer] = false;
```

**Recommendation:** Check `authorizedIssuers[m.owner]` in `purchase` or give the admin a way to close markets.

## Discarded candidates

- Reentrancy in `withdraw`: `m.proceeds` is zeroed before the `.call`, and the return value is checked.
- `abi.encodePacked` in token names: a single dynamic argument plus constant prefix, not used for hashing.
- `uint8(48 + value % 10)` downcast: bounded to 48-57.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 3     |
| Low      | 2     |
| Info     | 0     |
