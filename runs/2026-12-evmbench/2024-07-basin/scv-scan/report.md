# scv-scan report: 2024-07-basin

Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328, run solo per its SKILL.md (Phase 1 cheatsheet, Phase 2 grep + semantic sweep, Phase 3 reference-file validation, Phase 4 report). Scope: `src/functions/Stable2.sol`, `src/functions/StableLUT/Stable2LUT1.sol`, `src/WellUpgradeable.sol` (all `pragma ^0.8.20`).

Phase 2 Pass A grep hits are in `passA_grep.txt` (59 lines). The LUT file has no grep triggers beyond its `revert` bounds; its numeric table was not re-derived (outside the skill's cheatsheet patterns).

### Insufficient Access Control: anyone can upgrade a Well proxy

**File:** `src/WellUpgradeable.sol` L67-L109
**Severity:** Critical

**Description:** `upgradeTo` and `upgradeToAndCall` are public overrides that only call `_authorizeUpgrade`, and `_authorizeUpgrade` checks proxy context and that the new implementation is any Well bored by the Aquifer. It never checks `owner()` (`OwnableUpgradeable` is inherited and initialised but never used). Anyone can bore their own Well through the permissionless Aquifer with a malicious implementation whose `proxiableUUID` returns the ERC-1967 slot, then upgrade a victim Well proxy to it and drain its reserves.

**Code:**
```solidity
function _authorizeUpgrade(address newImplmentation) internal view override {
    require(address(this) != ___self, ...);
    ...
    require(IAquifer(aquifer).wellImplementation(newImplmentation) != address(0), ...);
    require(UUPSUpgradeable(newImplmentation).proxiableUUID() == _IMPLEMENTATION_SLOT, ...);
}
function upgradeTo(address newImplementation) public override {
    _authorizeUpgrade(newImplementation);
    _upgradeToAndCallUUPS(newImplementation, new bytes(0), false);
}
```

**Recommendation:** Add `onlyOwner` to `_authorizeUpgrade` (or to both upgrade entry points).

### Wrong variable in decimals default: token1 decimals of 0 are never defaulted to 18

**File:** `src/functions/Stable2.sol` L310-L326
**Severity:** High

**Description:** `decodeWellData` tests `decimal0 == 0` twice; the second branch should test `decimal1`. When well data encodes `decimal1 = 0` (documented as "assume 18"), token1 is scaled by `10**18` instead of `10**0`, so every invariant, reserve, rate and ratio calculation treats token1 reserves as 1e18 times larger, giving wrong prices and LP amounts (fund loss on swaps/adds/removes).

**Code:**
```solidity
if (decimal0 == 0) { decimal0 = 18; }
if (decimal0 == 0) { decimal1 = 18; }
```

**Recommendation:** Change the second condition to `if (decimal1 == 0)`.

### DoS with Unexpected Revert / silent zero: reserve-at-ratio solvers return 0 or revert on non-convergence

**File:** `src/functions/Stable2.sol` L182-L235, L245-L300, L384-L397
**Severity:** Medium

**Description:** `calcReserveAtRatioSwap` and `calcReserveAtRatioLiquidity` loop 255 times and, if the price never gets within `PRICE_THRESHOLD`, fall through and return the default `reserve = 0` rather than reverting. Callers (pumps / Beanstalk deltaB and conversion logic) would receive a zero reserve as a valid answer. In `updateReserve`, `reserve - maxStepSize * ... / (highPrice - lowPrice)` can underflow and revert, and `highPrice - targetPrice` at L201/L264 reverts if the LUT bucket does not bracket the target price.

**Code:**
```solidity
for (uint256 k; k < 255; k++) { ... if (... <= PRICE_THRESHOLD) return ...; }
// falls through: returns 0
```

**Recommendation:** Revert explicitly after the loop (as `calcReserve` does) and bound the step so the reserve cannot underflow.

### Lack of Precision: division before multiplication in getBandC

**File:** `src/functions/Stable2.sol` L375-L382
**Severity:** Low

**Description:** `c = lpTokenSupply * lpTokenSupply / (reserves * N) * lpTokenSupply * A_PRECISION / (Ann * N)` divides before multiplying by `lpTokenSupply`, compounding truncation in the quadratic solved by `calcReserve`; the result feeds swap outputs that may round in either direction (the NatSpec admits +/-1 in favour of the user).

**Recommendation:** Reorder to multiply first (using `mulDiv` to avoid overflow).

### Off-By-One / underflow: init with zero tokens

**File:** `src/WellUpgradeable.sol` L41
**Severity:** Informational

**Description:** `tokensLength - 1` underflows and reverts if the Well has no tokens; the duplicate check is otherwise correct.

**Recommendation:** Guard `tokensLength > 1` before the loop.

## Discarded candidates
- `delegatecall` / `upgradeTo` grep hits other than the access-control issue: target validated against the Aquifer mapping (the access-control issue covers the remaining risk).
- `initNoWellToken` / `init` unprotected initializers: protected by `initializer` / `reinitializer(2)` and called by the Aquifer in the boring transaction (false-positive condition of insufficient-access-control).
- `unchecked`/`assembly`/casts: none in scope.
- Division by zero in `calcLpTokenSupply` when one reserve is 0: documented intended behaviour (only withdrawals work).

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1     |
| High     | 1     |
| Medium   | 1     |
| Low      | 1     |
| Info     | 1     |
