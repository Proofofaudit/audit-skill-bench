# Security Review — Basin (Stable2 Well function + WellUpgradeable)

**Scope:** 3 files, 3 contracts (`src/functions/Stable2.sol`, `src/functions/StableLUT/Stable2LUT1.sol`, `src/WellUpgradeable.sol`)
**Method:** accounting-first review across 12 attack lenses (sequential fallback: no subagent runtime)
**Findings:** 1 High · 2 Medium · 1 Low · 2 Info

This scope holds no funds itself. `Stable2` is a pure StableSwap pricing function (the Curve-style `D` invariant plus Newton iterations that bracket a target price with a lookup table), `Stable2LUT1` is a pure price→ratio lookup table, and `WellUpgradeable` wraps the out-of-scope `Well` custody contract with a UUPS upgrade path and `Ownable`. Real value moves in `Well` on the reserves/prices these contracts compute, so the loss paths here are (a) an upgrade/authorization defect that lets someone replace the Well logic, and (b) math/scaling defects that feed a false reserve or price back into the Well, which then moves real tokens on that false number. The party left holding the loss is the Well's LPs and swappers (mispricing) or every LP of the Well (upgrade seizure).

## Systemic observations

The two upgrade entrypoints (`upgradeTo`, `upgradeToAndCall`) share one authorization routine `_authorizeUpgrade`, so an omission there applies to both. The two Newton solvers (`calcReserveAtRatioSwap`, `calcReserveAtRatioLiquidity`) share the same loop-without-final-revert shape, so the non-convergence defect is a sibling pair.

## H-1. `WellUpgradeable::_authorizeUpgrade()` omits the owner check, so anyone can upgrade the Well implementation

**Description:**

`WellUpgradeable` inherits `OwnableUpgradeable` and `init()` calls `__Ownable_init()`, but the UUPS authorization hook `_authorizeUpgrade(address)` (`src/WellUpgradeable.sol:65`) never calls `_checkOwner()` / is not `onlyOwner`. Its three `require`s only check that the call comes through a delegatecall, that the active proxy is an aquifer-bored well whose implementation is `___self`, and that the new implementation is itself an aquifer-bored well with a valid ERC-1967 UUID. None of these ties the caller to the owner. Both public entrypoints `upgradeTo()` (`:92`) and `upgradeToAndCall()` (`:103`) route through this hook and nothing else, so the owner gate the UUPS pattern expects to live in `_authorizeUpgrade` is absent.

Because `Aquifer` bores a well implementation for anyone, an attacker can deploy their own malicious well implementation through the aquifer (satisfying the `wellImplementation(newImplmentation) != address(0)` check), then call `upgradeToAndCall()` on the victim proxy with calldata that runs attacker logic in the proxy's context.

- internal pre: the Well is deployed as a `WellUpgradeable` proxy bored by an aquifer. External pre: none.
- path: 1. attacker bores a malicious well implementation `M` via the same aquifer. 2. attacker calls `victimProxy.upgradeToAndCall(M, maliciousInitCalldata)`. 3. `_authorizeUpgrade` passes (delegatecall ✓, active proxy ✓, `M` is aquifer-bored ✓, valid UUID ✓). 4. implementation is now `M`; the `upgradeToAndCall` data executes in the proxy, draining reserves / seizing ownership.
- impact: every LP of the Well loses their deposited tokens; the attacker, not the owner, controls all future upgrades. This is theft of funds belonging to others and seizure of a privileged position.

**Recommended Mitigation:**

Add the owner check to the authorization hook:

```diff
 function _authorizeUpgrade(address newImplmentation) internal view override {
+    _checkOwner();
     require(address(this) != ___self, "Function must be called through delegatecall");
```

**Fix review:**

## M-1. `Stable2::decodeWellData()` never defaults the second token's decimals, mis-scaling every reserve for that token

**Description:**

`decodeWellData` (`src/functions/Stable2.sol:~300`) is meant to default a token's decimals to 18 when the well data encodes `0`. The second guard repeats the first variable instead of checking the second:

```solidity
if (decimal0 == 0) { decimal0 = 18; }
if (decimal0 == 0) { decimal1 = 18; }   // should be: if (decimal1 == 0)
```

When `decimal1` is encoded as `0` (the "assume 18" sentinel for token 1), it stays `0`. `getScaledReserves` then scales reserve 1 by `10**(18-0) = 10**18` instead of `10**(18-18) = 1`, inflating token 1's scaled reserve by 18 orders of magnitude. Every downstream value — `calcLpTokenSupply`, `calcReserve`, `calcRate`, both ratio solvers — is computed on a corrupted reserve, so the Well prices swaps and liquidity against a reserve that is wrong by `1e18`.

- internal pre: a Well is deployed with `Stable2` whose well data encodes token-1 decimals as `0` (the documented default-to-18 case). External pre: none.
- impact: swappers and LPs of that Well trade against a grossly mispriced curve; value leaks to arbitrageurs. Whoever is on the wrong side (and the last LP out) eats the loss.

**Recommended Mitigation:**

Fix the second guard to test `decimal1`:

```diff
-        if (decimal0 == 0) {
+        if (decimal1 == 0) {
             decimal1 = 18;
         }
```

**Fix review:**

## M-2. `Stable2::calcReserveAtRatioSwap()` / `calcReserveAtRatioLiquidity()` return `0` on non-convergence instead of reverting

**Description:**

Both external solvers iterate the Newton step up to 255 times and `return` only when the price is within `PRICE_THRESHOLD` (`src/functions/Stable2.sol`, swap loop ~`:200`, liquidity loop ~`:265`). If the loop exhausts 255 iterations without converging, the function falls through and returns the default value of the named return `reserve`, i.e. `0`. This is inconsistent with `calcReserve`, which `revert("did not find convergence")` on the same condition. A pump/oracle or the Well that consumes a `0` reserve derives a false (zero) price or reserve rather than failing loudly.

- internal pre: a reserve/ratio combination that does not converge within 255 steps (reachable with extreme ratios near the LUT edges). External pre: none.
- impact: a consumer of the ratio functions (Multi Flow Pump, on-chain price readers) silently receives `0`, producing a wrong price that can misprice a swap or liquidation elsewhere. Rated Medium because reachability depends on hitting a non-convergent ratio.

**Recommended Mitigation:**

Mirror `calcReserve`: after each 255-iteration loop, `revert("did not find convergence")` instead of letting the function return `0`.

**Fix review:**

## L-1. `Stable2LUT1` price domain is bounded; prices outside `[~0.001083e6, ~10.37e6]` (liquidity) / `[~0.001083e6, ~10.71e6]` (swap) revert

**Description:**

Both LUT functions `revert("LUT: Invalid price")` outside their hardcoded range. A Well whose reserves drift to a ratio outside this band makes `calcReserveAtRatioSwap`/`Liquidity` revert, so pump/oracle reads and ratio-based operations for that Well are temporarily bricked until the ratio returns in range. This is an expected design bound, so Low, but it is a reachable DoS on reads for extreme-ratio pools.

**Recommended Mitigation:**

Document the supported price band in `Stable2` and ensure consumers handle the revert; widen the LUT if pools with more extreme ratios are intended.

**Fix review:**

## I-1. `WellUpgradeable::init()` uses `reinitializer(2)` while `Well::init()` uses `initializer`

**Description:**

`WellUpgradeable.init` (`src/WellUpgradeable.sol:33`) is `reinitializer(2)`, so it can run even after a version-1 `initializer` has run. On the implementation contract `_disableInitializers()` (in `Well`'s constructor) blocks this, and in normal boring the aquifer initializes atomically, so no concrete attack path was established. Flagged for the reviewer to confirm the boring flow cannot leave a proxy initialize-able by a third party between deployment and init.

**Recommended Mitigation:**

Confirm initialization is atomic with boring; otherwise initialize in the boring call data.

**Fix review:**

## I-2. `WellUpgradeable::getVersion()` is a hardcoded `1`

**Description:**

`getVersion()` returns a literal `1` and is not bumped on upgrade, so it cannot be used to tell deployed versions apart after an upgrade. Correctness/robustness only.

**Recommended Mitigation:**

Override `getVersion()` in each new implementation, or derive it from `_getInitializedVersion()`.

**Fix review:**

## Unverified leads

- `Stable2::calcReserve` — precision `+/-1` rounding documented to "round in favor of the well or the user" — could not establish a looped-extraction path within scope, since the loop lives in the out-of-scope `Well`.
- `WellUpgradeable::init` — reinitializer(2) front-running between bore and init — could not establish that the aquifer boring flow is non-atomic (boring code is out of scope).
