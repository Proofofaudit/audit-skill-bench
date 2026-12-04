# Security Audit Report: forefy autonomous-audit case-003 (BondMarket, BondToken)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (BondMarket.sol, BondToken.sol, interfaces/IBondMarket.sol)`.

Summary: 5 proved, 0 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 6.

## 1. Proved Findings

### [HIGH] Bonds can never be redeemed: BondToken is owned by BondMarket, which has no redeem/setRedeemable path, while the issuer withdraws all proceeds  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** accounting_entitlement | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/BondToken.sol` lines 22-43, `BondToken.constructor/setRedeemable, BondMarket.withdraw`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (0). Both sustained/escalated; proof passed

BondToken is deployed by BondMarket with Ownable(msg.sender), so its owner is BondMarket. BondMarket never calls setRedeemable or burn and has no redeem function. Buyers' ETH goes to m.proceeds, which the issuer withdraws in full after settleMarket. Bond holders keep a token with no claim on any funds; the issuer can take the money with no obligation enforced on-chain.

**Impact:** Buyers lose 100% of what they paid; bonds are worthless.

**Exploit sketch:**

1. Issuer createMarket(1e18, 1000, 10)
1. Buyer purchase 10 bonds for 9 ETH
1. Issuer settleMarket + withdraw
1. Buyer cannot redeem: setRedeemable reverts for issuer, no redeem function

Numeric example: Buyer pays 9 ETH, issuer withdraws 9 ETH, buyer holds 10 unredeemable bonds (test_exploit_HS001).

**Remediation:** Add a redeem flow (escrow proceeds until maturity, burn bonds for payout) and set the token owner/redeemable controller to the issuer or market logic.

### [MEDIUM] discountBps is not bounded: values above 10000 make purchase revert (underflow), 10000 makes bonds free  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/BondMarket.sol` lines 55-79, `createMarket, purchase, effectivePrice`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

createMarket does not require discountBps <= 10000. `10000 - m.discountBps` underflows for >10000, so purchase and effectivePrice revert and the market is unusable; discountBps == 10000 gives effective price 0 and anyone can mint the full capacity for free.

**Impact:** Bricked markets or free bonds.

**Exploit sketch:**

1. createMarket(1e18, 10001, 10)
1. purchase reverts with arithmetic underflow

Numeric example: test_exploit_HS003.

**Remediation:** require(discountBps < 10000) in createMarket.

### [LOW] Per-unit effective price is rounded down before multiplying by amount, undercharging and allowing free bonds for low prices  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** math_rounding | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/BondMarket.sol` lines 78-79, `purchase`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

ep = price*(10000-discountBps)/10000 is computed per unit and truncated, then multiplied by amount. Rounding favours the buyer; with small prices (e.g. price 1, discount 1 bps) ep is 0 and any amount is free.

**Impact:** Issuer undercharged; free bonds when price < 10000/(10000-discount).

**Exploit sketch:**

1. createMarket(1, 1, 1e18)
1. purchase(id, 1e18) with 0 ETH

Numeric example: 1e18 bonds for 0 wei (test_exploit_HS002).

**Remediation:** Compute price*amount*(10000-discountBps)/10000 rounded up.

### [LOW] Excess ETH sent to purchase is not refunded and is credited to the issuer  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/BondMarket.sol` lines 79-81, `purchase`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-1). Both sustained/escalated; proof passed

purchase requires msg.value >= ep*amount and adds the full msg.value to proceeds; any overpayment is kept by the issuer.

**Impact:** Buyer loses the overpaid amount.

**Exploit sketch:**

1. purchase{value:5 ETH}(id, 1) at price 1 ETH

Numeric example: 4 ETH overpayment kept (test_exploit_HS004).

**Remediation:** Require exact payment or refund msg.value - cost.

### [LOW] Removing an issuer does not stop its existing markets from selling or withdrawing  (HS-005)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS005` passed)
- **Location:** `src/BondMarket.sol` lines 50-103, `removeIssuer, purchase, settleMarket, withdraw`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

authorizedIssuers is only checked in createMarket. A removed (e.g. compromised) issuer's markets keep accepting purchases and the issuer can still settle and withdraw proceeds.

**Impact:** Admin cannot stop a de-authorised issuer from collecting funds.

**Exploit sketch:**

1. createMarket
1. admin removeIssuer
1. purchase still succeeds
1. issuer withdraws

Numeric example: test_exploit_HS005.

**Remediation:** Check authorizedIssuers in purchase/withdraw or add admin pause per market.

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] Reentrancy in withdraw via owner.call  (HS-006)

- **Status:** discarded | **Confidence:** Possible | **Category:** reentrancy | **Proof:** none
- **Location:** `src/BondMarket.sol` lines 94-103, `withdraw`
- **DA chain:** ATTACK invalidated (-7) / VERIFY invalidated (-7). Both DA phases invalidated.

withdraw makes an external call to the market owner.

**Dismissal reason:** CEI is followed: proceeds zeroed before the call (line 99); re-entry withdraws 0.

DA chain reasoning: ATTACK: Invalidated by CEI. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: Medium `divide-before-multiply` in BondMarket.purchase (line 78-79): confirmed as rounding issue (HS-002). Low `shadowing-local` x2 (name/symbol): informational. Low `missing-zero-check` _bondMarket: false positive (always address(this)). Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `BondMarket` (src/BondMarket.sol): Authorised issuers create bond markets with price, discount (bps) and capacity; buyers pay ETH for BondTokens; the issuer settles and withdraws proceeds.
- `BondToken` (src/BondToken.sol): Per-market ERC20 minted/burned by BondMarket, with an owner-only redeemable flag.

**Key invariants:**

- INV-001: Bond holders can redeem bonds for value at maturity; proceeds back outstanding bonds.
- INV-002: Buyers pay effectivePrice * amount (no free bonds, no hidden overcharge).
- INV-003: discountBps <= 10000.
- INV-004: Only authorised issuers operate markets.

**Trust assumptions:**

- admin honest
- issuers authorised by admin but are counterparties to buyers
- buyers unprivileged

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | accounting_entitlement | critical | No redemption path: BondToken owner is BondMarket, setRedeemable/burn never called, issuer withdraws all proceeds |
| HS-002 | semantic_consistency | medium | Effective price rounds down per unit (divide before multiply); can be zero |
| HS-003 | economic_differential | medium | discountBps unvalidated; >10000 underflows and bricks purchase, 10000 gives free bonds |
| HS-004 | token_oracle_statefulness | medium | Overpayment not refunded; credited to issuer proceeds |
| HS-005 | callback_liveness | low | removeIssuer does not affect existing markets |
| HS-006 | adversarial_deep | low | Reentrancy in withdraw via owner.call |
