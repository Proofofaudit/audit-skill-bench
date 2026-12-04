# Smart Contract Security Audit Report (2024-07-basin)

## Executive Summary

**Contract:** in-scope files of `2024-07-basin` (scope.txt)
**Audit Date:** 2026-12-04
**Auditor:** auditmos/skills (c958b3a), run by Kiro (model: Kiro Auto default)

**Skills triggered ("Complete security audit" per README):** audit-state-validation, audit-math-precision, audit-reentrancy, audit-slippage, audit-oracle, audit-signature

**Findings Overview:**
- Critical: 1
- High: 0
- Medium: 3
- Low: 6

Method: the skills declare `allowed-tools: Read, Grep, Glob`, so the audit was done by reading and grepping the
code against each skill's reference.md patterns, example.md and checklist.md, plus skills/always-checklist.md.
PoCs were not compiled or run (the skills do not ask for execution); attack flows are given in each finding.

## Findings

---

### [CRITICAL] Finding #1: Anyone can upgrade a WellUpgradeable proxy: _authorizeUpgrade has no owner check

**Pattern / skill:** audit-state-validation pattern #6 (missing access control)

**Location:** `src/WellUpgradeable.sol:65-107` (_authorizeUpgrade / upgradeTo / upgradeToAndCall)

**Description and attack flow:**

audit-state-validation pattern #6 (missing access control). upgradeTo and upgradeToAndCall are public and only call _authorizeUpgrade, which checks that the call is a delegatecall, that the current implementation was bored by the Aquifer and that the new implementation is any Well bored by the same Aquifer. It never checks msg.sender against owner() (OwnableUpgradeable is inherited and initialized but onlyOwner is never used). Aquifer.boreWell is permissionless and accepts any implementation address, so an attacker can bore a clone of a malicious contract that reports the right aquifer() and proxiableUUID(), then call upgradeTo/upgradeToAndCall on any WellUpgradeable ERC1967 proxy and take over its storage and token reserves.

**Vulnerable Code:**

```solidity
    function _authorizeUpgrade(address newImplmentation) internal view override {
        // verify the function is called through a delegatecall.
        require(address(this) != ___self, "Function must be called through delegatecall");

        // verify the function is called through an active proxy bored by an aquifer.
        address aquifer = aquifer();
        address activeProxy = IAquifer(aquifer).wellImplementation(_getImplementation());
        require(activeProxy == ___self, "Function must be called through active proxy bored by an aquifer");

        // verify the new implmentation is a well bored by an aquifier.
        require(
            IAquifer(aquifer).wellImplementation(newImplmentation) != address(0),
            "New implementation must be a well implmentation"
        );

        // verify the new implmentation is a valid ERC-1967 implmentation.
        require(
            UUPSUpgradeable(newImplmentation).proxiableUUID() == _IMPLEMENTATION_SLOT,
            "New implementation must be a valid ERC-1967 implmentation"
        );
    }

    /**
     * @notice Upgrades the implementation of the proxy to `newImplementation`.
     * Calls {_authorizeUpgrade}.
     * @dev `upgradeTo` was modified to support ERC-1167 minimal proxies
     * cloned (Bored) by an Aquifer.
     */
    function upgradeTo(address newImplementation) public override {
        _authorizeUpgrade(newImplementation);
        _upgradeToAndCallUUPS(newImplementation, new bytes(0), false);
```

---

### [MEDIUM] Finding #2: WellUpgradeable.init is unprotected and sets the caller as owner (initializer front-running / re-init after Well.init)

**Pattern / skill:** audit-state-validation pattern #6 and #1

**Location:** `src/WellUpgradeable.sol:33-54` (init / initNoWellToken)

**Description and attack flow:**

audit-state-validation pattern #6 and #1. init is external with reinitializer(2) and no access control, and calls __Ownable_init(), which makes msg.sender the owner. On an ERC1967 proxy deployed without init calldata, or on a Well bored with version-1 initialization (Well.init or initNoWellToken), any account can call init first, become owner and set the LP token name/symbol/EIP-712 domain. initNoWellToken is also callable by anyone on an uninitialized proxy.

**Vulnerable Code:**

```solidity
    function init(string memory _name, string memory _symbol) external override reinitializer(2) {
        __ERC20Permit_init(_name);
        __ERC20_init(_name, _symbol);
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();
        __Ownable_init();

        IERC20[] memory _tokens = tokens();
        uint256 tokensLength = _tokens.length;
        for (uint256 i; i < tokensLength - 1; ++i) {
            for (uint256 j = i + 1; j < tokensLength; ++j) {
                if (_tokens[i] == _tokens[j]) {
                    revert DuplicateTokens(_tokens[i]);
                }
            }
        }
    }

    /**
     * @notice `initNoWellToken` allows for the Well to be initialized without deploying a Well token.
     */
    function initNoWellToken() external initializer {}
```

---

### [MEDIUM] Finding #3: decodeWellData never defaults decimal1 to 18 (checks decimal0 twice)

**Pattern / skill:** audit-math-precision pattern #9 (decimal assumption errors) / #3

**Location:** `src/functions/Stable2.sol:310-325` (decodeWellData)

**Description and attack flow:**

audit-math-precision pattern #9 (decimal assumption errors) / #3. The second branch is `if (decimal0 == 0) decimal1 = 18;` instead of checking decimal1. A Well whose well data encodes 0 for token1 (documented as 'assume 18 decimals') keeps decimal1 = 0, so getScaledReserves multiplies reserve1 by 1e18 instead of 1. Every price, LP supply, swap and reserve-at-ratio result for that Well is wrong by a factor of up to 1e18, which lets traders extract value from LPs or breaks the pool.

**Vulnerable Code:**

```solidity
    function decodeWellData(bytes memory data) public view virtual returns (uint256[] memory decimals) {
        (uint256 decimal0, uint256 decimal1) = abi.decode(data, (uint256, uint256));

        // if well data returns 0, assume 18 decimals.
        if (decimal0 == 0) {
            decimal0 = 18;
        }
        if (decimal0 == 0) {
            decimal1 = 18;
        }
        if (decimal0 > 18 || decimal1 > 18) revert InvalidTokenDecimals();

        decimals = new uint256[](2);
        decimals[0] = decimal0;
        decimals[1] = decimal1;
    }
```

---

### [MEDIUM] Finding #4: calcReserveAtRatioSwap / calcReserveAtRatioLiquidity return 0 silently when the 255-step search does not converge

**Pattern / skill:** audit-state-validation pattern #4 (unchecked/implicit return)

**Location:** `src/functions/Stable2.sol:220-238, 288-303` (calcReserveAtRatioSwap / calcReserveAtRatioLiquidity)

**Description and attack flow:**

audit-state-validation pattern #4 (unchecked/implicit return). Both loops exit after 255 iterations without reverting, so the function returns the default reserve = 0. calcReserve in the same contract reverts on non-convergence, but these two do not. Callers (pumps / Beanstalk deltaB and convert logic) receive a reserve of 0 and treat it as a valid target, producing a wildly wrong deltaB or capped reserve.

**Vulnerable Code:**

```solidity
        for (uint256 k; k < 255; k++) {
            scaledReserves[j] = updateReserve(pd, scaledReserves[j]);

            // calculate scaledReserve[i]:
            scaledReserves[i] = calcReserve(scaledReserves, i, lpTokenSupply, abi.encode(18, 18));
            // calc currentPrice:
            pd.currentPrice = _calcRate(scaledReserves, i, j, lpTokenSupply);

            // check if new price is within 1 of target price:
            if (pd.currentPrice > pd.targetPrice) {
                if (pd.currentPrice - pd.targetPrice <= PRICE_THRESHOLD) {
                    return scaledReserves[j] / (10 ** (18 - decimals[j]));
                }
            } else {
                if (pd.targetPrice - pd.currentPrice <= PRICE_THRESHOLD) {
                    return scaledReserves[j] / (10 ** (18 - decimals[j]));
                }
            }
        }
```

---

### [LOW] Finding #5: Lookup table reverts for prices outside [0.001083, ~10.4], making reserve-at-ratio calls revert

**Pattern / skill:** audit-oracle pattern #6 (unhandled revert, no fallback)

**Location:** `src/functions/StableLUT/Stable2LUT1.sol:34-35, 721-728, 747-748, 2163-2167` (getRatiosFromPriceLiquidity / getRatiosFromPriceSwap)

**Description and attack flow:**

audit-oracle pattern #6 (unhandled revert, no fallback). Both LUT functions revert with 'LUT: Invalid price' when the target price is below 0.001083e6 or above 10.37089e6 / 10.709509e6. Stable2.calcReserveAtRatio* does not catch this, so any integration that calls them with an extreme ratio (for example during a depeg) reverts instead of returning a bounded value.

**Vulnerable Code:**

```solidity
                                if (price < 0.001083e6) {
                                    revert("LUT: Invalid price");
```

---

### [LOW] Finding #6: updateReserve divides by (highPrice - lowPrice) and can underflow on the decrement branch

**Pattern / skill:** audit-math-precision

**Location:** `src/functions/Stable2.sol:387-399` (updateReserve)

**Description and attack flow:**

audit-math-precision. The step is maxStepSize * |targetPrice - currentPrice| / (highPrice - lowPrice). There is no check that the subtraction `reserve - step` cannot underflow when currentPrice moves outside the LUT bracket, and no guard for highPrice == lowPrice. Either case reverts the reserve-at-ratio calculation.

**Vulnerable Code:**

```solidity
    function updateReserve(PriceData memory pd, uint256 reserve) internal pure returns (uint256) {
        if (pd.targetPrice > pd.currentPrice) {
            // if the targetPrice is greater than the currentPrice,
            // the reserve needs to be decremented to increase currentPrice.
            return reserve
                - pd.maxStepSize * (pd.targetPrice - pd.currentPrice) / (pd.lutData.highPrice - pd.lutData.lowPrice);
        } else {
            // if the targetPrice is less than the currentPrice,
            // the reserve needs to be incremented to decrease currentPrice.
            return reserve
                + pd.maxStepSize * (pd.currentPrice - pd.targetPrice) / (pd.lutData.highPrice - pd.lutData.lowPrice);
        }
    }
```

---

### [LOW] Finding #7: calcReserve rounds the output reserve down, so rounding can favor the user instead of the Well

**Pattern / skill:** audit-math-precision pattern #7 (rounding leaks value)

**Location:** `src/functions/Stable2.sol:114-144` (calcReserve)

**Description and attack flow:**

audit-math-precision pattern #7 (rounding leaks value). The converged reserve is truncated by `reserve / 10**(18 - decimals[j])` and the NatSpec states precision is +/-1 and 'may round in favor of the well or the user'. When Well uses calcReserve to compute the post-swap reserve of the output token, rounding down increases amountOut by up to 1 unit per swap. For low-decimal tokens this is a repeatable leak from LPs.

**Vulnerable Code:**

```solidity
    function calcReserve(
        uint256[] memory reserves,
        uint256 j,
        uint256 lpTokenSupply,
        bytes memory data
    ) public view returns (uint256 reserve) {
        uint256[] memory decimals = decodeWellData(data);
        uint256[] memory scaledReserves = getScaledReserves(reserves, decimals);

        // avoid stack too deep errors.
        (uint256 c, uint256 b) = getBandC(a * N * N, lpTokenSupply, j == 0 ? scaledReserves[1] : scaledReserves[0]);
        reserve = lpTokenSupply;
        uint256 prevReserve;

        for (uint256 i; i < 255; ++i) {
            prevReserve = reserve;
            reserve = _calcReserve(reserve, b, c, lpTokenSupply);
            // Equality with the precision of 1
            // scale reserve down to original precision
            if (reserve > prevReserve) {
                if (reserve - prevReserve <= 1) {
                    return reserve / (10 ** (18 - decimals[j]));
                }
            } else {
                if (prevReserve - reserve <= 1) {
                    return reserve / (10 ** (18 - decimals[j]));
                }
            }
        }
        revert("did not find convergence");
    }
```

---

### [LOW] Finding #8: getBandC divides before multiplying when computing c

**Pattern / skill:** audit-math-precision pattern #1

**Location:** `src/functions/Stable2.sol:375-382` (getBandC)

**Description and attack flow:**

audit-math-precision pattern #1. c = D*D / (x*N) * D * A_PRECISION / (Ann*N) truncates D^2/(2x) before multiplying by D, losing precision for small reserves; calcLpTokenSupply similarly computes dP with sequential divisions. The error is small for large reserves but grows for small or low-decimal pools.

**Vulnerable Code:**

```solidity
    function getBandC(
        uint256 Ann,
        uint256 lpTokenSupply,
        uint256 reserves
    ) private pure returns (uint256 c, uint256 b) {
        c = lpTokenSupply * lpTokenSupply / (reserves * N) * lpTokenSupply * A_PRECISION / (Ann * N);
        b = reserves + (lpTokenSupply * A_PRECISION / Ann);
    }
```

---

### [LOW] Finding #9: calcLpTokenSupply divides by zero when exactly one reserve is zero and does not revert on non-convergence

**Pattern / skill:** audit-state-validation pattern #3 (unexpected empty/zero inputs)

**Location:** `src/functions/Stable2.sol:74-103` (calcLpTokenSupply)

**Description and attack flow:**

audit-state-validation pattern #3 (unexpected empty/zero inputs). The early return only handles both reserves being 0; if one reserve is 0, `scaledReserves[k] * N` is 0 and the loop reverts with division by zero (acknowledged in a comment). After 255 iterations without convergence the function returns the last estimate instead of reverting.

**Vulnerable Code:**

```solidity
    function calcLpTokenSupply(
        uint256[] memory reserves,
        bytes memory data
    ) public view returns (uint256 lpTokenSupply) {
        if (reserves[0] == 0 && reserves[1] == 0) return 0;
        uint256[] memory decimals = decodeWellData(data);
        // scale reserves to 18 decimals.
        uint256[] memory scaledReserves = getScaledReserves(reserves, decimals);

        uint256 Ann = a * N * N;

        uint256 sumReserves = scaledReserves[0] + scaledReserves[1];
        if (sumReserves == 0) return 0;
        lpTokenSupply = sumReserves;
        for (uint256 i = 0; i < 255; i++) {
            uint256 dP = lpTokenSupply;
            // If division by 0, this will be borked: only withdrawal will work. And that is good
            dP = dP * lpTokenSupply / (scaledReserves[0] * N);
            dP = dP * lpTokenSupply / (scaledReserves[1] * N);
            uint256 prevReserves = lpTokenSupply;
            lpTokenSupply = (Ann * sumReserves / A_PRECISION + (dP * N)) * lpTokenSupply
                / (((Ann - A_PRECISION) * lpTokenSupply / A_PRECISION) + ((N + 1) * dP));
            // Equality with the precision of 1
            if (lpTokenSupply > prevReserves) {
                if (lpTokenSupply - prevReserves <= 1) return lpTokenSupply;
            } else {
                if (prevReserves - lpTokenSupply <= 1) return lpTokenSupply;
            }
        }
    }
```

---

### [LOW] Finding #10: init underflows when the Well has no tokens

**Pattern / skill:** audit-state-validation pattern #3

**Location:** `src/WellUpgradeable.sol:40-48` (init)

**Description and attack flow:**

audit-state-validation pattern #3. `tokensLength - 1` underflows and reverts for an empty token list; there is also no check for at least two tokens as required by Stable2 (N = 2).

**Vulnerable Code:**

```solidity
        IERC20[] memory _tokens = tokens();
        uint256 tokensLength = _tokens.length;
        for (uint256 i; i < tokensLength - 1; ++i) {
            for (uint256 j = i + 1; j < tokensLength; ++j) {
                if (_tokens[i] == _tokens[j]) {
                    revert DuplicateTokens(_tokens[i]);
                }
            }
        }
```

---

## Checklist Results

audit-state-validation
- [x] Multi-step processes verify previous steps: ✗ (init is reinitializer(2) callable by anyone, Finding: init front-running)
- [x] Empty/zero inputs validated: ✗ (zero token list, single zero reserve)
- [x] Return values checked: ✗ (reserve-at-ratio returns 0 on non-convergence)
- [x] Access control on administrative functions: ✗ (upgradeTo/upgradeToAndCall have no owner check)
- [x] Array length checks: ✓ (fixed N = 2)
- [x] Pause mechanism: n/a (no pause in scope)

audit-math-precision
- [x] Multiply before divide: ✗ (getBandC)
- [x] Rounding to zero checks: ✓ (no fee math in scope)
- [x] Decimal scaling consistent: ✗ (decodeWellData decimal1 default bug)
- [x] SafeCast for downcasts: ✓ (no downcasts)
- [x] Rounding in favor of protocol: ✗ (calcReserve rounds down, acknowledged +/-1)

audit-reentrancy: ✓ No external calls in Stable2/LUT (pure/view); WellUpgradeable upgrade path inherits Well's nonReentrant on swaps. No finding.
audit-slippage: ✓ Slippage parameters live in Well.sol (out of scope); Stable2 is pure pricing. No finding.
audit-oracle: ✗ LUT reverts outside its price range (Pattern #6); pump/TWAP code is out of scope.
audit-signature: ✓ Permit comes from OpenZeppelin ERC20PermitUpgradeable (false-positive rule). No finding.
always-checklist: token compatibility (fee-on-transfer, rebasing) handled in Well.sol, out of scope.
