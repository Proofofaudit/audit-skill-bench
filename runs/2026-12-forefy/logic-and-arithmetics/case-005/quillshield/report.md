# QuillShield BSA Audit — logic-and-arithmetics case-005

Scope: `YieldVault.sol`, `VaultRegistry.sol`, `interfaces/IVault.sol`
Layers used: input-arithmetic (ERC4626-style inflation, rounding), state-invariant, semantic-guard, oracle-flashloan (balanceOf pricing), external-call. Proxy, signature, reentrancy (guarded, plain ERC20), DoS: N/A.

## Phase 1: Behavioral Decomposition

```
Contract: YieldVault
Type: DeFi (share vault) -> ETE Yes, ACTE Yes, SITE Yes
States: active / paused
Key Invariants:
  - totalShares == Σ shares[user]
  - a user redeems at most the shares they own
  - share price = (balance - accumulatedFees) / totalShares
Privileged Roles: owner (fees, pause)
Value Entry/Exit Points: deposit (in), redeem, collectFees (out)

Contract: VaultRegistry
Type: Utility -> ACTE Lite, SITE Lite
```

## Findings

### [F-1] Shares are not tracked per user: anyone can redeem all vault assets
Severity: Critical  |  Confidence: 99% (E=1.0, F=1.0, I=5, FP=0.05)
Location: YieldVault.sol#L58-L78, deposit(), redeem()
Root Cause: `deposit` only increments `totalShares`; there is no `balanceOf`/`shares[user]` mapping. `redeem(shares)` never checks or burns the caller's shares (sum invariant `totalShares == Σ user shares` cannot exist).
Exploit: 1. Users deposit 1000 tokens. 2. Attacker with no deposit calls `redeem(totalShares)`. 3. Receives the full balance minus 0.1% fee.
Impact: Total loss of all deposits.
Fix: track `shares[msg.sender]` (mint on deposit, require and burn on redeem), e.g. inherit ERC20/ERC4626.
PoC:
```solidity
vm.prank(alice); vault.deposit(1000e18);
vm.prank(att); vault.redeem(vault.totalShares());
assertApproxEqAbs(token.balanceOf(att), 999e18, 1e18);
```

### [F-2] First-depositor / donation inflation: share price uses `balanceOf(this)` with no virtual offset
Severity: High  |  Confidence: 70% (E=1.0, F=0.7, I=4, FP=0.15)
Location: YieldVault.sol#L59-L62, deposit(); #L84-L93
Root Cause: `shares = assets * supply / balanceOf(this)` rounds down; donations raise the denominator. `ZeroShares` revert stops the zero-share case but not the rounding theft.
Exploit: 1. Attacker deposits 1 wei (1 share). 2. Donates 10_000e18. 3. Victim deposits 19_999e18 → `shares = 19_999e18 * 1 / (10_000e18+1) = 1`. 4. Attacker's share now redeems ~half of 30_000e18, stealing ~5_000e18.
Impact: Theft from early depositors.
Fix: virtual shares/assets (OZ `_decimalsOffset`), internal asset accounting, or minimum first deposit.

### [F-3] Accumulated fees stay inside `balanceOf` and are counted in share price; last redeemer takes the owner's fees
Severity: Medium  |  Confidence: 42% (E=1.0, F=0.7, I=3, FP=0.5)
Location: YieldVault.sol#L70-L75 redeem(), #L95-L100 collectFees()
Root Cause: State-invariant `price = (balance - fees)/shares` is broken: `redeem` and `convertTo*` use the raw balance. Fees inflate other holders' redemptions; then `collectFees` removes them, so holders' value drops (or `collectFees` reverts if the last redeemer already took the balance).
Impact: Mispriced deposits/redemptions; owner fees can be lost; `collectFees` DoS.
Fix: use `balance - accumulatedFees` everywhere.

### [F-4] Dust remaining when `totalShares == 0` is captured by the next depositor; fee rounds to zero for small redeems
Severity: Low  |  Confidence: 15%
Location: YieldVault.sol#L61, #L72
Root Cause: With `supply == 0` but nonzero balance, `shares = assets` grants the leftovers; `assets * 10 / 10000 == 0` for `assets < 1000`.
Fix: handle leftovers explicitly; round fee up.

### [F-5] Pause blocks redemptions
Severity: Low  |  Confidence: 15%
Location: YieldVault.sol#L68, #L102-L105
Root Cause: `whenNotPaused` on `redeem` lets the owner lock user funds indefinitely.
Fix: allow redemptions while paused.

### [F-6] VaultRegistry: deactivated vaults cannot be reactivated or re-registered; asset not validated
Severity: Info  |  Confidence: 10%
Location: VaultRegistry.sol#L36-L48

## Summary

| ID | Title | Severity |
|---|---|---|
| F-1 | No per-user shares, anyone redeems all | Critical |
| F-2 | Donation / first-depositor inflation | High |
| F-3 | Fees counted in share price | Medium |
| F-4 | Leftover dust / zero fee | Low |
| F-5 | Pause blocks redeem | Low |
| F-6 | Registry rigidity | Info |

PoC written for Critical/High, not executed (see run.md).
