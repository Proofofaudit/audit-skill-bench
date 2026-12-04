# Security Audit Report: forefy logic-and-arithmetics case-015 (BondingCurve, CurveConfig)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (BondingCurve.sol, CurveConfig.sol, interfaces/IBondingCurve.sol)`.

Summary: 3 proved, 2 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [CRITICAL] BondingCurve tracks only totalSupply, so anyone can sell tokens they never bought and drain the reserve  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/BondingCurve.sol` lines 53-79, `buy, sell`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

buy increases totalSupply but credits no balance to the buyer (there is no token ledger or ERC20). sell only checks tokenAmount <= totalSupply and pays reserveBalance * tokenAmount / totalSupply to msg.sender. Any account can sell the entire supply and take all reserve tokens deposited by buyers.

**Impact:** Theft of the whole reserve.

**Exploit sketch:**

1. Alice buys with 1000 reserve
1. Eve sell(1000) without holding tokens

Numeric example: Eve receives 990 reserve (test_exploit_HS001).

**Remediation:** Mint/burn a real ERC20 balance per user and burn from msg.sender on sell.

### [HIGH] Buy formula subtracts SCALE (1e6) from a square root that is only 1e3-scaled, so every buy after the first underflows and reverts  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/BondingCurve.sol` lines 56-90, `buy, spotBuyPrice`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (1). Both sustained/escalated; proof passed

tokensOut = totalSupply * (sqrt(reserveBalance * SCALE / oldReserve) - SCALE) / SCALE. sqrt(ratio * 1e6) is about 1e3 * sqrt(ratio), far below SCALE = 1e6 for any realistic ratio, so the subtraction underflows. After the first purchase the curve cannot sell tokens; spotBuyPrice also reverts. The correct form is sqrt(ratio * SCALE^2) - SCALE.

**Impact:** Market permanently unusable for buyers after the first buy.

**Exploit sketch:**

1. Alice buy(100)
1. Bob buy(100) reverts 0x11

Numeric example: sqrt(2e6) = 1414 < 1e6 (test_exploit_HS002).

**Remediation:** Compute _sqrt(newReserve * SCALE * SCALE / oldReserve) - SCALE (or use fixed-point power).

### [MEDIUM] CurveConfig.checkAndRecordTrade is callable by anyone for any trader, and BondingCurve never calls it, so limits are unenforced and anyone can put a trader into cooldown  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/CurveConfig.sol` lines 33-41, `checkAndRecordTrade, canTrade`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

checkAndRecordTrade has no caller restriction and writes lastTradeTime for an arbitrary trader; BondingCurve ignores CurveConfig entirely. Max buy/sell and cooldown protections do not apply to curve trades, while any integration relying on canTrade can be griefed by resetting cooldowns.

**Impact:** Trade limits absent; cooldown griefing.

**Exploit sketch:**

1. Eve checkAndRecordTrade(alice, 0, 0)
1. canTrade(alice) false

Numeric example: test_exploit_HS003.

**Remediation:** Restrict to the curve and call it from buy/sell.

## 2. Confirmed (Unproven)

### [MEDIUM] Buy and sell use inconsistent pricing (sqrt curve vs linear pro-rata) and the first buyer gets tokens 1:1  (HS-004)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** economic_differential | **Proof:** none
- **Location:** `src/BondingCurve.sol` lines 53-79, `buy, sell, currentPrice`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

sell pays reserveBalance * tokenAmount / totalSupply (average price), while buy follows a sqrt curve; for a 50% reserve ratio the marginal sell price should be 2x the average. Even with HS-002 fixed, buy-then-sell round trips do not match the curve, letting early buyers extract value from later ones; RESERVE_RATIO is declared but unused.

**Impact:** Value transfer between traders; curve semantics broken.

**Remediation:** Implement both directions with the same Bancor formula using RESERVE_RATIO.

### [LOW] buy ignores the return value of reserve.transferFrom  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/BondingCurve.sol` lines 54-55, `buy`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

With a false-returning reserve token, buy credits reserveBalance and supply without receiving tokens; fee-on-transfer tokens over-credit reserveBalance.

**Impact:** Accounting break with non-standard reserves.

**Remediation:** Check the result / SafeERC20 and use balance deltas.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [INFORMATIONAL] RESERVE_RATIO constant unused  (HS-005)

- **Status:** discarded | **Confidence:** Possible | **Category:** other | **Proof:** none
- **Location:** `src/BondingCurve.sol` lines 16-16, `-`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Unused constant.

**Dismissal reason:** Covered by HS-004 (curve semantics); no separate impact.

DA chain reasoning: ATTACK: Duplicate. VERIFY: Duplicate.

## Static Analysis Summary

Slither 0.11.2: High `unchecked-transfer` in buy (reserve.transferFrom): confirmed low (HS-006). Medium `divide-before-multiply` in sell: minor. Low `reentrancy-benign`: buy is nonReentrant. Low `timestamp` x2: benign. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `BondingCurve` (src/BondingCurve.sol): Bancor-style curve (50% reserve ratio, sqrt formula) minting/burning an internal supply against a reserve ERC20, with a sell fee.
- `CurveConfig` (src/CurveConfig.sol): Trade limits and per-trader cooldown, intended to gate curve trades.

**Key invariants:**

- INV-001: Only holders can sell their tokens; sum(balances) == totalSupply.
- INV-002: buy returns tokens per the curve formula without overflow/underflow for valid inputs.
- INV-003: reserveBalance equals reserve tokens held minus accumulated fees.
- INV-004: Trades obey CurveConfig limits and cooldowns.

**Trust assumptions:**

- owner honest
- traders untrusted

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | No per-user token balances: sell burns tokens the caller never bought |
| HS-002 | semantic_consistency | high | sqrt scale mismatch: sqrt(x*1e6) is 1e3-scaled but SCALE 1e6 subtracted |
| HS-003 | access_control | medium | CurveConfig.checkAndRecordTrade permissionless and not wired in |
| HS-004 | economic_differential | medium | Buy/sell asymmetry: linear sell vs sqrt buy; first buyer 1:1 |
| HS-005 | semantic_consistency | low | RESERVE_RATIO unused |
| HS-006 | token_oracle_statefulness | low | Unchecked transferFrom in buy |
