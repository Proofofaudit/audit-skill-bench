# scv-scan report: logic-and-arithmetics case-015

Scope: `src/BondingCurve.sol`, `src/CurveConfig.sol`, `src/interfaces/IBondingCurve.sol` (pragma ^0.8.0).

### Insufficient Access Control: no per-user token balances, so anyone can sell the whole supply

**File:** `BondingCurve.sol` L53-L79
**Severity:** Critical

**Description:** `buy` only increases the global `totalSupply`. No token is minted and no balance is recorded for the buyer. `sell(tokenAmount)` only checks `tokenAmount <= totalSupply` and never checks that the caller holds tokens. Anyone can call `sell(totalSupply, 0)` and take the entire reserve.

**Code:**
```solidity
totalSupply += tokensOut;            // buy: no balance credited
...
if (tokenAmount > totalSupply) revert ExceedsSupply();   // sell: no ownership check
```

**Recommendation:** Keep `balanceOf` (or mint/burn an ERC20), and burn from `msg.sender` in `sell`.

### Lack of Precision / wrong scaling in buy formula: sqrt result is in 1e3 scale, so buys revert

**File:** `BondingCurve.sol` L56-L61, L86-L90
**Severity:** High

**Description:** `_sqrt(ratio * SCALE)` with `SCALE = 1e6` returns a value scaled by 1e3, not 1e6. Subtracting `SCALE` underflows unless the reserve grows about 1,000,000-fold in one buy. After the first purchase, every normal `buy` and `spotBuyPrice` reverts, so the curve is unusable. Even where it does not revert, `tokensOut` is badly mispriced.

**Code:**
```solidity
_sqrt(reserveBalance * SCALE / (reserveBalance - reserveAmount)) - SCALE
```

**Recommendation:** Use `_sqrt(ratio * SCALE * SCALE)` (or a fixed-point power function such as Bancor's), and round in the protocol's favour.

### Buy and sell use inconsistent pricing (arbitrage)

**File:** `BondingCurve.sol` L53-L79
**Severity:** Medium

**Description:** `buy` uses the square-root curve (reserve ratio 50%), while `sell` pays the average price `reserveBalance * tokenAmount / totalSupply`. The two do not give the same price for a round trip, so buy-then-sell (or the reverse order across users) extracts value from the reserve at other holders' expense. The first buyer gets tokens 1:1, which sets an arbitrary initial price.

**Recommendation:** Use the integral of the same curve for both directions.

### Unchecked transferFrom / fee-on-transfer in buy

**File:** `BondingCurve.sol` L54-L55
**Severity:** Medium

**Description:** The `transferFrom` result is ignored, and `reserveBalance` is credited with the nominal `reserveAmount`. With a false-returning token, buyers get supply for free. With fee-on-transfer tokens, `reserveBalance` overstates the real holdings, and the last sellers cannot be paid.

**Recommendation:** Check the return value with `SafeERC20`, and credit the balance difference.

### feeBps unbounded in constructor; CurveConfig is unused and permissionless

**File:** `BondingCurve.sol` L47-L51; `CurveConfig.sol` L30-L38
**Severity:** Low

**Description:** The constructor accepts `feeBps > 10000`, which makes `sell` underflow. `setFeeBps` caps it at 500. `CurveConfig` is never used by the curve, so its trade limits and cooldowns do not apply. `checkAndRecordTrade` can be called by anyone for any `trader`, so once it is wired in, griefers can keep any address in cooldown.

**Recommendation:** Validate `feeBps` in the constructor. Restrict `checkAndRecordTrade` to the curve, and call it from `buy`/`sell`.

## Discarded candidates

- Reentrancy: `nonReentrant` on buy and sell.
- `_sqrt` loop: Babylonian method, converges quickly.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 1     |
| Medium   | 2     |
| Low      | 1     |
| Info     | 0     |
