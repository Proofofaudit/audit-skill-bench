# ZeroSkills report: logic-and-arithmetics case-015

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/BondingCurve.sol`, `src/CurveConfig.sol`, `src/interfaces/IBondingCurve.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `totalSupply`, `reserveBalance`, `accumulatedFees`, `lastTradeTime`. |
| symmetry-sniper | PASS | Pairs: `buy`/`sell`, `spotBuyPrice`/`spotSellPrice`, `updateConfig`/`checkAndRecordTrade`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

`BondingCurve` stores only `totalSupply`. There is no per-holder balance mapping: `buy` adds `tokensOut` to the total without crediting the buyer, and `sell` subtracts from the total without debiting the seller. This is the root of H-1.

## Findings

### [H-1] No holder balances; anyone can `sell` tokens they never bought (slot-sleuth phase 2 missing write / symmetry-sniper buy-sell diff)

- File: `BondingCurve.sol`, lines 53-79, functions `buy`, `sell`
- `sell` only checks `tokenAmount <= totalSupply` and pays `reserveBalance * tokenAmount / totalSupply`.
- Exploit: after others buy, an attacker with no tokens calls `sell(totalSupply, 0)` and receives the whole `reserveBalance` minus the fee.
- Impact: theft of all reserve tokens.
- Fix: track balances (make the curve an ERC20) and burn from `msg.sender`.

### [H-2] `buy` takes the square root of a 1e6-scaled ratio, so every buy after the first reverts (symmetry-sniper, pair math)

- File: `BondingCurve.sol`, lines 59-61 and 86-90, functions `buy`, `spotBuyPrice`
- `reserveBalance * SCALE / oldReserve` is the ratio scaled by 1e6. Its square root is scaled by 1e3, but the code subtracts `SCALE` (1e6). For any ratio below 1e6 (the reserve would have to grow a million-fold) `_sqrt(...) - SCALE` underflows and `buy` reverts.
- Impact: after the first purchase the curve only sells; nobody can buy. With H-1 this leaves the reserve exposed and the market dead. If the intended fix is applied in only one of `buy`/`spotBuyPrice`, quotes and fills diverge.
- Fix: `_sqrt(ratio * SCALE)` so the result is scaled by 1e6 before subtracting `SCALE`.

### [M-1] `buy` ignores the `transferFrom` return value (symmetry-sniper, asset-movement diff)

- File: `BondingCurve.sol`, line 54, function `buy`
- `sell` checks `transfer`, `buy` does not. With a reserve token that returns `false`, `reserveBalance` and `totalSupply` increase with no tokens received, and a later `sell` pays out real reserve backing other users.

### [M-2] `CurveConfig.checkAndRecordTrade` is permissionless and unused by the curve

- File: `CurveConfig.sol`, lines 33-41
- Anyone can call it for any `trader`, resetting their `lastTradeTime` and putting them into cooldown. `BondingCurve` never calls it, so buy/sell limits and cooldowns are not enforced on trades.
- Fix: restrict to the curve and call it from `buy`/`sell`.

### [L-1] Spot sell price is the average reserve per token, not the curve's marginal price

- File: `BondingCurve.sol`, lines 68-95
- With a 50 % reserve ratio the marginal price is `2 * reserve / supply`, but `sell` pays `reserve / supply`, so `currentPrice` and the two quote functions describe different curves.
