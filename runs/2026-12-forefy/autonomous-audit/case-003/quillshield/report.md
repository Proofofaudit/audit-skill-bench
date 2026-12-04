# QuillShield BSA Audit — autonomous-audit case-003

Scope: `BondMarket.sol`, `BondToken.sol`, `interfaces/IBondMarket.sol`
Layers used: semantic-guard, state-invariant, input-arithmetic, reentrancy, external-call. Oracle, proxy, signature, DoS: N/A or nothing found.

## Phase 1: Behavioral Decomposition

```
Contract: BondMarket
Type: DeFi (bond sale market) -> ETE Yes, ACTE Yes, SITE Yes
States: market {open, settled}
Key Invariants:
  - sold <= capacity
  - proceeds == sum(msg.value) paid into market until withdrawn
  - buyer pays price * (1 - discount) per bond unit
  - bond holders can redeem (BondToken.redeemable / burn exists)
Privileged Roles: admin (issuers), issuer/market owner (settle, withdraw)
Value Entry/Exit Points: purchase (ETH in), withdraw (ETH out)

Contract: BondToken
Type: Token (ERC20) -> ETE Yes, ACTE Lite, SITE Lite
States: redeemable flag
Key Invariants: totalSupply == market.sold
Privileged Roles: bondMarket (mint/burn), Ownable owner (= BondMarket, the deployer)
Value Entry/Exit Points: none directly
```

## Findings

### [F-1] Per-unit price is rounded down before multiplying by amount: bonds can be bought for zero or below price
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: BondMarket.sol#L78-L79, purchase(); #L105-L108 effectivePrice()
Root Cause: `ep = price * (10000 - discountBps) / 10000` truncates per unit, then `ep * amount` multiplies the truncation error by `amount` (division before multiplication). `amount` is in BondToken base units (18 decimals), so a natural per-unit price is small (e.g. `price = 1` wei per base unit = 1 ETH per token). With any discount `ep == 0`.
Exploit:
1. Issuer creates a market `price = 1, discountBps = 500, capacity = 1000e18`.
2. `ep = 1 * 9500 / 10000 = 0`.
3. Attacker calls `purchase(id, 1000e18)` with `msg.value = 0` and receives the full capacity.
Impact: Entire market capacity minted for free (or at a large discount below the intended price); issuer receives nothing.
Fix: `uint256 cost = Math.mulDiv(m.price * amount, 10000 - m.discountBps, 10000, Math.Rounding.Ceil); require(msg.value >= cost);`
PoC:
```solidity
vm.prank(issuer); uint id = bm.createMarket(1, 500, 1000e18);
vm.prank(attacker); bm.purchase{value: 0}(id, 1000e18);
assertEq(BondToken(bondToken).balanceOf(attacker), 1000e18);
```

### [F-2] `discountBps` is not bounded: values above 10000 brick the market, 10000 makes bonds free
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=3, FP=0.5)
Location: BondMarket.sol#L55-L72, createMarket()
Root Cause: No `require(discountBps < 10000)`. `10000 - discountBps` underflows (reverts) in `purchase` and `effectivePrice` when `> 10000`; equals 0 when `== 10000`.
Exploit: issuer typo `discountBps = 10000` -> anyone buys full capacity for 0 ETH.
Fix: `require(discountBps < 10000, "bad discount");`

### [F-3] Overpayment is kept: excess `msg.value` is not refunded
Severity: Medium  |  Confidence: 34% (E=1.0, F=0.7, I=2, FP=0.4)
Location: BondMarket.sol#L79-L81, purchase()
Root Cause: Check is `msg.value >= ep * amount` and the full `msg.value` is added to `proceeds`.
Exploit: buyer sends a rounded-up amount; the excess goes to the issuer on `withdraw`.
Impact: Buyer loses any overpaid ETH.
Fix: refund `msg.value - cost`, or require exact payment.

### [F-4] Bonds can never be redeemed: `setRedeemable` is owned by BondMarket which never calls it, and `burn` is never used
Severity: Medium  |  Confidence: 40% (E=1.0, F=0.7, I=4, FP=0.7)
Location: BondToken.sol#L27, #L36-L43; BondMarket.sol#L86-L103
Root Cause: `BondToken` is deployed by `BondMarket`, so `Ownable(msg.sender)` makes BondMarket the owner. BondMarket has no function to call `setRedeemable` or `burn`, and no redemption/repayment flow. `settleMarket` + `withdraw` hand all ETH to the issuer at any time.
Exploit: 1. Buyers purchase bonds. 2. Issuer settles immediately and withdraws all proceeds. 3. Bond holders have no on-chain claim.
Impact: Bond holders' funds rely entirely on off-chain trust in the issuer; redemption state is permanently unreachable.
Fix: add a redemption path in BondMarket (issuer deposits repayment, holders burn to claim) or let the issuer own the token.

### [F-5] Removing an issuer does not affect its existing markets
Severity: Low  |  Confidence: 15%
Location: BondMarket.sol#L50-L53, removeIssuer(); #L74 purchase(); #L86 settleMarket(); #L94 withdraw()
Root Cause: `authorizedIssuers` is only checked in `createMarket`. A removed (e.g. compromised) issuer keeps selling and withdrawing.
Fix: check `authorizedIssuers[m.owner]` in purchase/withdraw, or add an admin market pause.

### [F-6] Zero-amount purchases allowed
Severity: Info  |  Confidence: 10%
Location: BondMarket.sol#L74, purchase()
Root Cause: `amount == 0` passes, emitting misleading events and letting a nonzero `msg.value` be donated.
Fix: `require(amount > 0)`.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | Rounded-down unit price, free / underpriced bonds | High |
| F-2 | Unbounded discountBps | Medium |
| F-3 | Overpayment not refunded | Medium |
| F-4 | No redemption path, redeemable unreachable | Medium |
| F-5 | Removed issuer keeps operating markets | Low |
| F-6 | Zero-amount purchase | Info |

PoC code written for High findings, not executed (see run.md).
