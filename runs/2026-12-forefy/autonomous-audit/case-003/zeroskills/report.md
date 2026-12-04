# ZeroSkills report: autonomous-audit case-003

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/BondMarket.sol`, `src/BondToken.sol`, `src/interfaces/IBondMarket.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `Market` struct writes through storage references and mapping writes. |
| symmetry-sniper | PASS | Pairs: `BondToken.mint`/`burn`, `purchase`/(redeem), `addIssuer`/`removeIssuer`, `settleMarket`/`withdraw`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Slot-sleuth inventory

`markets[id]` is written whole in `createMarket` and through `Market storage m` elsewhere. No memory copies, assembly or proxies. Nothing to report.

## Findings

### [M-1] Bonds are minted on purchase but can never be burned or redeemed (symmetry-sniper, pair diff)

- Files: `BondMarket.sol` lines 74-103 (`purchase`, `withdraw`); `BondToken.sol` lines 32-43 (`mint`, `burn`, `setRedeemable`)
- Pair: `BondToken.mint` / `BondToken.burn`, and `purchase` with its missing inverse (redeem). `burn` is `onlyBondMarket` and `setRedeemable` is `onlyOwner`, where the owner is `BondMarket` (it deploys the token). `BondMarket` never calls `burn` or `setRedeemable` and has no redeem function.
- Sequence: buyers pay ETH in `purchase`; the issuer calls `settleMarket` and `withdraw` and takes all `proceeds`. Bondholders hold tokens with no on-chain claim: `redeemable` is stuck at `false` and no path burns tokens for value.
- Impact: buyer funds go one way; bond tokens cannot be redeemed through the protocol, and the `redeemable` flag is dead code.
- Fix: add a redemption path in `BondMarket` (funded by the issuer) that checks `redeemable` and calls `burn`, and expose `setRedeemable` through the market.

### [M-2] Overpayment in `purchase` is kept as issuer proceeds (symmetry-sniper, value diff)

- File: `BondMarket.sol`, lines 74-84, function `purchase`
- `purchase` requires `msg.value >= ep * amount` but credits the full `msg.value` to `m.proceeds` and refunds nothing. The amount of bonds minted depends only on `amount`.
- Impact: any excess ETH (a buyer paying against a stale `effectivePrice`, or rounding margin) is transferred to the issuer on `withdraw`. The buyer loses the difference.
- Fix: require exact payment or refund `msg.value - ep * amount`.

### [L-1] Effective price rounds down and `discountBps` is unbounded (symmetry-sniper, rounding)

- File: `BondMarket.sol`, lines 55-79, functions `createMarket`, `purchase`
- `ep = price * (10000 - discountBps) / 10000` rounds down per unit, and the total is `ep * amount`. For small `price` values `ep` becomes 0 and bonds are free. `discountBps` is not bounded: `10000` makes every bond free, and above `10000` the subtraction underflows so `purchase` and `effectivePrice` always revert, bricking the market.
- Fix: bound `discountBps < 10000` in `createMarket` and compute `price * amount * (10000 - discountBps)` rounding up.
