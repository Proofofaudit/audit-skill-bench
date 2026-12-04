# sc-auditor report: 2024-07-basin

Skill: Archethect/sc-auditor `security-auditor` v2.0.0 at commit 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8, run in serial-fallback mode (no Agent tool in this harness; each phase prompt executed inline in order). Mode: default.

Root: `/projects/sandbox/calibration/evmbench-r3/2024-07-basin/solo/sc-auditor/work`. Scope: 3 files from scope.txt.

## 1. Proved Findings

### [CRITICAL] Anyone can upgrade a WellUpgradeable proxy to an arbitrary implementation and drain it

- ID: HS-B01 | Status: verified | Confidence: Confirmed | Category: access_control
- Location: src/WellUpgradeable.sol L64-109 (upgradeTo / upgradeToAndCall / _authorizeUpgrade)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_B01`)
- DA chain: attack sustained (2), verify sustained (2)

`_authorizeUpgrade` only checks that the call is a delegatecall, that the current implementation and `newImplementation` were bored by the Well's Aquifer, and that `proxiableUUID()` returns the ERC-1967 slot. It never checks `owner()`. `upgradeTo` and `upgradeToAndCall` are overridden without `onlyOwner`/`onlyProxy`. `Aquifer.boreWell` is permissionless and accepts any implementation, so an attacker can bore a malicious implementation and upgrade any WellUpgradeable proxy to it, taking every reserve token.

**Impact:** Total loss of all tokens held by every upgradeable Well proxy; ownership becomes meaningless.

**Exploit sketch:**

1. Deploy EvilWell (WellUpgradeable + drain())
2. Aquifer.boreWell(EvilWell, immutableData, init, 0)
3. proxy.upgradeTo(boredEvil)
4. EvilWell(proxy).drain(token0/1, attacker)

Numeric example: Pool with 1,000,000 BEAN (6 dec) and 1,000 WETH: attacker ends with all of it (PoC passes)

**Remediation:** Require `msg.sender == owner()` (onlyOwner) in `_authorizeUpgrade`.

### [HIGH] Stable2.decodeWellData never defaults decimal1 to 18 (checks decimal0 twice)

- ID: HS-B02 | Status: verified | Confidence: Confirmed | Category: semantic_consistency
- Location: src/functions/Stable2.sol L305-320 (decodeWellData)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_B02`)
- DA chain: attack sustained (0), verify sustained (0)

The second default branch reads `if (decimal0 == 0) { decimal1 = 18; }`. Because decimal0 was already set to 18, this never runs, so a Well whose data encodes decimal1 as 0 (documented as 'assume 18 decimals') keeps decimal1 = 0. `getScaledReserves` then multiplies reserve1 by 10**18. All Stable2 maths for that Well (calcLpTokenSupply, calcReserve, calcRate, calcReserveAtRatio*) use wrongly scaled reserves: with realistic reserves the Newton loop overflows and every add/remove/swap reverts; with small reserves it misprices token1 by 1e18.

**Impact:** Wells deployed with the documented 0-means-18 encoding for token1 are mispriced or unusable; funds added before discovery may be stuck or traded at wrong prices.

**Exploit sketch:**

1. Deployer bores Stable2 Well with data (6, 0)
2. calcLpTokenSupply scales reserve1 by 1e18
3. Newton loop overflows -> add/swap revert

Numeric example: reserves (1e12, 1e24): decimals(6,18) gives a valid supply; decimals(6,0) reverts with overflow (PoC)

**Remediation:** Use `if (decimal1 == 0) decimal1 = 18;`.

### [MEDIUM] init() stays callable after initNoWellToken(): anyone can initialise and become owner

- ID: HS-B03 | Status: verified | Confidence: Confirmed | Category: access_control
- Location: src/WellUpgradeable.sol L33-54 (init / initNoWellToken)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS_B03`)
- DA chain: attack sustained (1), verify sustained (0)

`initNoWellToken` is `initializer` (sets version 1) while `init` is `reinitializer(2)` and calls `__Ownable_init`, which makes `msg.sender` the owner. A proxy initialised with `initNoWellToken` can therefore be initialised again by anyone through `init`, who becomes owner and sets the LP token name/symbol.

**Impact:** Ownership hijack of such proxies (and LP token metadata).

**Exploit sketch:**

1. Owner deploys ERC1967Proxy with initNoWellToken()
2. Attacker calls init('x','y')
3. owner() == attacker

Numeric example: PoC passes

**Remediation:** Give both init paths the same version or restrict `init` to the deployer.

### [MEDIUM] calcReserveAtRatioSwap silently returns 0 (and calcReserveAtRatioLiquidity reverts) when the solver does not converge

- ID: HS-B04 | Status: verified | Confidence: Confirmed | Category: math_rounding
- Location: src/functions/Stable2.sol, src/functions/StableLUT/Stable2LUT1.sol L173-296 (calcReserveAtRatioSwap / calcReserveAtRatioLiquidity)
- Proof: foundry_poc (`.sc-auditor-work/pocs/Sweep.t.sol::test_exploit_HS_B04_sweep`)
- DA chain: attack sustained (0), verify sustained (0)

Both functions run at most 255 Newton steps with a step size fixed from the LUT bracket and return `reserve` only inside the loop. If the loop exits without meeting PRICE_THRESHOLD, the swap variant returns the default 0 instead of reverting; the liquidity variant reverts (underflow in updateReserve/calcReserve). A sweep with balanced 1e24 reserves found target prices (0.057, 0.094, 0.168, 0.205) where calcReserveAtRatioSwap returns 0, and prices (0.057, 0.094, 0.131) where calcReserveAtRatioLiquidity reverts.

**Impact:** Callers that use these functions to compute deltaB / target reserves (Beanstalk, pumps) receive 0 or a revert for valid prices, producing wrong mint/sow decisions or DoS.

**Exploit sketch:**

1. Move pool to a price where the solver fails
2. Consumer calls calcReserveAtRatioSwap
3. Gets 0

Numeric example: reserves (1e24,1e24), ratios (57000,1e6): calcReserveAtRatioSwap == 0

**Remediation:** Revert (or fall back) after the loop and adapt the step size.

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

### [LOW] calcReserve rounding (+/-1 and floor on down-scaling) may favour the swapper

- ID: HS-B05 | Status: candidate | Confidence: Possible | Category: math_rounding
- Location: src/functions/Stable2.sol L114-143 (calcReserve)
- Proof: none
- DA chain: attack degraded (-4), verify degraded (-4)

calcReserve converges to +/-1 and floors when scaling back to token decimals; the NatSpec states the result may round in favour of the user. Swaps computing amountOut = reserveBefore - calcReserve can receive up to one smallest unit extra.

**Impact:** Dust-level value leakage per swap.

### [LOW] getBandC divide-before-multiply loses precision in the c term

- ID: HS-B06 | Status: candidate | Confidence: Possible | Category: math_rounding
- Location: src/functions/Stable2.sol L375-382 (getBandC)
- Proof: none
- DA chain: attack degraded (-3), verify degraded (-3)

c = D*D/(x*N)*D*A_PRECISION/(Ann*N) truncates before multiplying by D, reducing accuracy of calcReserve for small reserves (Slither divide-before-multiply).

**Impact:** Small precision drift in reserve estimates.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Upgrade path depends on Aquifer calls

- ID: HS-B07 | Status: discarded | Confidence: Possible | Category: callback_liveness
- Location: src/WellUpgradeable.sol L22-31 (notDelegatedOrIsMinimalProxy)
- Proof: none
- DA chain: attack invalidated (-6), verify invalidated (-6)

Hotspot claimed the upgrade path could be blocked by the Aquifer.

**Dismissal reason:** Aquifer address is an immutable clone argument and Aquifer has no admin or upgrade path; the call cannot be made to revert.

### [LOW] Stable2 rejects >18-decimal tokens

- ID: HS-B08 | Status: discarded | Confidence: Possible | Category: token_integration
- Location: src/functions/Stable2.sol L316-316 (decodeWellData)
- Proof: none
- DA chain: attack invalidated (-6), verify invalidated (-6)

Hotspot claimed DoS for >18-decimal tokens.

**Dismissal reason:** Documented limitation (@dev Limited to tokens with a maximum of 18 decimals; README lists high decimals out of scope).

## Static Analysis Summary

Slither 0.11.2 (project slither config absent; run as `slither . --json`): 841 results overall, 60 touching scope files (0 high, 9 medium, 4 low, 47 informational). Medium: divide-before-multiply in Stable2 (calcLpTokenSupply, getBandC, calcReserveAtRatioSwap) -> assessed as real precision concern only for getBandC (HS-B06); uninitialized-local `pd` (false positive, struct fields are all assigned before use). Low: shadowing-local `aquifer` (false positive). Aderyn: not installed (setup warning). Cyfrin checklist loaded (370 items).

## System Map Summary

WellUpgradeable = Well (ERC20Permit LP token + ReentrancyGuard + ClonePlus immutable args) + UUPSUpgradeable + OwnableUpgradeable. Wells are EIP-1167 clones bored by a permissionless Aquifer; an ERC1967Proxy points at a bored clone. Upgrade auth in _authorizeUpgrade checks only that the proxy and the new implementation were bored by the Aquifer. Stable2 is a 2-token Curve stableswap well function (A from LUT, 18-decimal scaling from well data); calcReserveAtRatioSwap/Liquidity use Stable2LUT1 brackets plus a 255-step Newton loop. Key invariants: INV-001 only the owner can change the implementation; INV-002 decimals in well data are applied so all reserves are 18-decimal; INV-003 calcReserveAtRatio* returns a reserve whose rate is within PRICE_THRESHOLD of target or reverts; INV-004 LP supply/reserve calculations round against the user.

## Run notes

User gates: MAP and HUNT gates answered by the benchmark operator with 'confirm' and 'all'. Solodit search_findings unavailable (needs SOLODIT_API_KEY and network), so contrastive precedent steps were skipped. Echidna/Medusa/Halmos MCP tools not built (proof_tools default: only foundry enabled). PoCs: `.sc-auditor-work/pocs/Exploit.t.sol`, `Sweep.t.sol`, run with FOUNDRY_TEST=.sc-auditor-work/pocs forge test (FOUNDRY_SOLC_VERSION=0.8.20).
