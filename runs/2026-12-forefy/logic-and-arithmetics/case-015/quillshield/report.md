# QuillShield BSA Audit — logic-and-arithmetics case-015

Scope: `BondingCurve.sol`, `CurveConfig.sol`, `interfaces/IBondingCurve.sol`
Layers used: input-arithmetic (primary, curve math), state-invariant, semantic-guard, external-call, reentrancy (guarded). Oracle, proxy, signature: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: BondingCurve
Type: DeFi / Token (continuous token, 50% reserve ratio) -> ETE Yes, ACTE Yes, SITE Yes
States: empty / live
Key Invariants:
  - totalSupply == Σ holder balances
  - reserveBalance == reserve tokens held - accumulatedFees
  - sell(x) returns <= what buying x cost (no round-trip profit)
Privileged Roles: owner (fee, collect)
Value Entry/Exit Points: buy (in), sell, collectFees (out)

Contract: CurveConfig
Type: Utility (trade limits) -> ACTE Yes, SITE Lite
Privileged Roles: owner
```

## Arithmetic analysis

`buy` (L59-L61): `_sqrt(newR * 1e6 / oldR)` is sqrt of a 1e6-scaled ratio, i.e. a 1e3-scaled value, then `- SCALE (1e6)`. For any ratio < 1e6 the subtraction underflows.

## Findings

### [F-1] No per-holder balances: anyone can `sell` the whole supply and drain the reserve
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: BondingCurve.sol#L53-L79, buy(), sell()
Root Cause: `buy` only increases `totalSupply`; no `balanceOf` mapping or token mint. `sell` checks `tokenAmount <= totalSupply` only (sum invariant `totalSupply == Σ balances` cannot hold).
Exploit: 1. Users buy (reserve grows). 2. Attacker, with no tokens, calls `sell(totalSupply, 0)`. 3. Receives `reserveBalance - fee`.
Impact: Total loss of the reserve.
Fix: track balances (ERC20 mint/burn) and burn from `msg.sender` in `sell`.
PoC:
```solidity
vm.prank(alice); curve.buy(1000e18, 0);
vm.prank(att); curve.sell(curve.totalSupply(), 0);
assertGt(reserve.balanceOf(att), 990e18);
```

### [F-2] Buy formula underflows: every purchase after the first reverts
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: BondingCurve.sol#L59-L61 buy(); #L86-L90 spotBuyPrice()
Root Cause: `_sqrt(ratio * 1e6)` yields a 1e3-scaled number (e.g. ratio 2 → 1414) but `SCALE` (1e6) is subtracted. Correct form is `_sqrt(ratio * SCALE * SCALE) - SCALE` (or `_sqrt(newR*1e12/oldR) - 1e6`).
Exploit: after the first buyer, `buy` reverts for any deposit smaller than ~1e6x the current reserve; the market is frozen with only sells working (combined with F-1, only the attacker profits).
Impact: Bonding curve unusable; price discovery broken.
Fix: correct the scaling and add tests against the Bancor formula.

### [F-3] Sell pays the average price, not the curve integral; buy/sell are asymmetric
Severity: Medium  |  Confidence: 30% (E=0.7, F=0.7, I=3, FP=0.5)
Location: BondingCurve.sol#L68-L79 sell(); #L92-L95
Root Cause: `reserveOut = reserveBalance * tokenAmount / totalSupply` (linear share) while `buy` uses the 50% reserve-ratio curve. Round trips are mispriced; early sellers extract more than the curve allows from late holders (or less, depending on position).
Fix: use the inverse curve `R * (1 - (1 - x/S)^2)`.

### [F-4] `CurveConfig` limits are never enforced, and `checkAndRecordTrade` is permissionless
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.7, I=3, FP=0.7)
Location: CurveConfig.sol#L33-L41; BondingCurve.sol#L53-L79
Root Cause: BondingCurve never calls the config. Anyone can call `checkAndRecordTrade(victim, 0, 0)` to reset the victim's cooldown, so if wired in as-is, it allows griefing every trader indefinitely.
Fix: call it from BondingCurve and restrict the caller to the curve.

### [F-5] Unchecked `transferFrom` in `buy`; fee-on-transfer over-credits reserve
Severity: Medium  |  Confidence: 30% (E=1.0, F=0.4, I=4, FP=0.5)
Location: BondingCurve.sol#L54-L55
Root Cause: Return value ignored (unlike `sell`/`collectFees`), so a false-returning reserve token gives free buys; credited by nominal amount.
Fix: SafeERC20 + balance delta.

### [F-6] First buyer sets the price 1:1 and constructor fee is unbounded
Severity: Low  |  Confidence: 15%
Location: BondingCurve.sol#L47-L57
Root Cause: `tokensOut = reserveAmount` for the first buy (dust first buy fixes a tiny base); constructor does not apply the 500 bps cap of `setFeeBps`.
Fix: seed initial supply/reserve; cap fee in constructor.

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | No holder balances, anyone sells all | Critical |
| F-2 | sqrt scaling underflow freezes buys | High |
| F-3 | Linear sell vs curve buy | Medium |
| F-4 | CurveConfig unused / permissionless record | Medium |
| F-5 | Unchecked transferFrom / FoT | Medium |
| F-6 | First buy price / constructor fee | Low |

PoC written for Critical/High findings, not executed (see run.md).
