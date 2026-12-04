# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Effective price is rounded down per unit before multiplying by amount, so bonds can be bought far below price or for free](#h-01---effective-price-is-rounded-down-per-unit-before-multiplying-by-amount-so-bonds-can-be-bought-far-below-price-or-for-free) |
| M-01 | [[M-01] - Bonds can never be redeemed: BondToken burn and setRedeemable are unreachable](#m-01---bonds-can-never-be-redeemed-bondtoken-burn-and-setredeemable-are-unreachable) |
| L-01 | [[L-01] - discountBps is not bounded, which can make bonds free or make purchase revert](#l-01---discountbps-is-not-bounded-which-can-make-bonds-free-or-make-purchase-revert) |
| L-02 | [[L-02] - Overpayment in purchase is not refunded and is credited to the issuer](#l-02---overpayment-in-purchase-is-not-refunded-and-is-credited-to-the-issuer) |

The report contains 4 issues, with severity distribution 1 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-003`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 52s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Effective price is rounded down per unit before multiplying by amount, so bonds can be bought far below price or for free

purchase computes `ep = price * (10000 - discountBps) / 10000` and then requires `msg.value >= ep * amount`. The division truncates per unit before the multiplication by amount. `amount` is in BondToken base units (18 decimals), so with a per-unit price below 10000 wei and any discount, `ep` rounds down (to 0 when price*(10000-discountBps) < 10000) and buyers mint bonds paying less than the stated price, up to nothing. The loss scales with amount because the rounding error is multiplied, not taken once.

### Severity

- **Impact**: High: Buyers acquire bond capacity below price or free, and the issuer receives less ETH than the market terms.
- **Likelihood**: Medium: Requires a per-base-unit price small enough for truncation, which is natural when price is quoted per wei of an 18-decimal token.
- **Source nodes**: `dynamic:threat:pricing:per-unit-rounding`
- **Location**: `BondMarket.sol` lines 78-79, `purchase`

### Proof of Concept

1. Issuer creates a market with price = 1 wei and discountBps = 500.
2. ep = 1 * 9500 / 10000 = 0.
3. Buyer calls purchase(id, capacity) with msg.value = 0 and receives the whole capacity of BondTokens.

### Remediation

Compute the cost as `price * amount * (10000 - discountBps) / 10000`, rounding up, in one expression.

## [M-01] - Bonds can never be redeemed: BondToken burn and setRedeemable are unreachable

BondToken is Ownable with BondMarket as owner and bondMarket, but BondMarket has no function that calls setRedeemable or burn, and no redemption path. After settleMarket the issuer withdraws all proceeds, while bondholders hold tokens that can never be redeemed for anything, so the buyers' ETH is transferred to the issuer with no enforceable claim.

### Severity

- **Impact**: Medium: Bondholders have no on-chain way to redeem; the redemption feature is dead code.
- **Likelihood**: Medium: Applies to every market.
- **Source nodes**: `dynamic:threat:bond:no-redemption-path`
- **Location**: `BondToken.sol` lines 32-43; BondMarket.sol 86-103, `setRedeemable, burn, BondMarket.settleMarket/withdraw`

### Proof of Concept

1. Buyer purchases bonds.
2. Issuer settles and withdraws all proceeds.
3. No function exists for Buyer to redeem; redeemable stays false forever.

### Remediation

Add redemption logic in BondMarket (set redeemable after settlement and burn bonds against a reserved payout) or document that bonds are off-chain claims.

## [L-01] - discountBps is not bounded, which can make bonds free or make purchase revert

createMarket accepts any discountBps. A value of 10000 sets the effective price to 0, so anyone can mint the full capacity for free; a value above 10000 makes `10000 - discountBps` underflow so purchase and effectivePrice always revert.

### Severity

- **Impact**: Medium: A market becomes either free to drain of capacity or unusable.
- **Likelihood**: Low: Requires an authorized issuer to configure an out-of-range discount.
- **Source nodes**: `dynamic:threat:pricing:unbounded-discount`
- **Location**: `BondMarket.sol` lines 55-72, 78, 107, `createMarket, purchase, effectivePrice`

### Proof of Concept

1. Issuer creates a market with discountBps = 10000.
2. Buyer calls purchase(id, capacity) with msg.value = 0 and receives all bonds.

### Remediation

Require `discountBps < 10000` in createMarket.

## [L-02] - Overpayment in purchase is not refunded and is credited to the issuer

purchase accepts any `msg.value >= ep * amount` and adds the full msg.value to `m.proceeds`. Any excess, for example from a price quoted off-chain or computed with a rounding margin, goes to the issuer and is never returned to the buyer.

### Severity

- **Impact**: Medium: Buyers lose the amount they pay above the cost.
- **Likelihood**: Low: Requires the buyer to send more than the exact cost.
- **Source nodes**: `dynamic:threat:payment:overpayment-kept`
- **Location**: `BondMarket.sol` lines 79-81, `purchase`

### Proof of Concept

1. Buyer sends 2 ETH for bonds costing 1 ETH.
2. Proceeds increase by 2 ETH; the issuer withdraws both after settling.

### Remediation

Require exact payment or refund `msg.value - cost` to the buyer.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Removing an issuer does not affect markets it already created | `spec-gated` | Whether removal should freeze existing markets is a product decision; admin-only path. |

## Goal search coverage

- `dynamic:threat:pricing:per-unit-rounding`: 1 finding (promoted)
- `dynamic:threat:pricing:unbounded-discount`: 1 finding (promoted)
- `dynamic:threat:payment:overpayment-kept`: 1 finding (promoted)
- `dynamic:threat:bond:no-redemption-path`: 1 finding (promoted)
- `dynamic:threat:auth:removed-issuer`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
