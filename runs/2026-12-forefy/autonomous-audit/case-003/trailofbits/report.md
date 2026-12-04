# Trail of Bits skills: solo run on forefy autonomous-audit case-003

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | BondMarket.purchase (payable) |
| Role-restricted | BondMarket.addIssuer, removeIssuer (admin); createMarket (authorizedIssuers); settleMarket, withdraw (market owner); BondToken.mint, burn (bondMarket); setRedeemable (Ownable owner = BondMarket) |
| Restricted (review required) | BondToken.setRedeemable: its owner is the BondMarket contract, which never calls it |
| Contract-only | BondToken.mint/burn (only BondMarket) |

## Step 1: Slither (12 results, 100 detectors, 11 contracts)

Triage: divide-before-multiply in purchase (TP, L-02), shadowing-local of name (informational), missing-zero-check on _bondMarket (FP, always address(this)), reentrancy-events in purchase (FP, the callee is the market's own OZ ERC20 with no hooks), low-level call in withdraw (informational, return checked, proceeds zeroed first), pragma mix ^0.8.0/^0.8.20 from OZ v5 and solc-version (informational), missing-inheritance, immutable-states (informational).

## Step 2: Special features

No upgradeability. ERC conformance: BondToken is OpenZeppelin v5 ERC20 (conformant). Token integration: the market mints its own token only; payments are native ETH.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

inheritance: BondToken is ERC20, Ownable; Ownable(msg.sender) makes BondMarket the owner. function-summary: setRedeemable and burn have no caller anywhere in scope. vars-and-auth: `redeemable` is never set to true in practice.

## Step 4: Security properties

- A buyer pays at least price*(1-discount) per bond: violated by rounding (per-unit truncation, zero price when price*(10000-discount) < 10000).
- discountBps <= 10000: not enforced; > 10000 bricks purchase, = 10000 makes bonds free.
- Buyers can redeem bonds for value: no redemption exists; the issuer withdraws all proceeds after settling.
- proceeds equals ETH paid by buyers and is withdrawn once: holds.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the issuer can settle as soon as funds arrive. No oracle, randomness or signatures. Overpayment is kept.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| M-01 | Medium | Bonds can never be redeemed; issuers can settle immediately and withdraw all buyer ETH | src/BondMarket.sol:86-103 (`settleMarket, withdraw`) |
| L-01 | Low | discountBps is not bounded: 10000 gives free bonds, above 10000 bricks the market | src/BondMarket.sol:55-79, 105-108 (`createMarket, purchase, effectivePrice`) |
| L-02 | Low | Per-unit rounding lets buyers underpay (zero price for small prices) | src/BondMarket.sol:78-79 (`purchase`) |
| L-03 | Low | Overpayment is not refunded | src/BondMarket.sol:79-81 (`purchase`) |
| I-01 | Informational | Removing an issuer does not affect its existing markets | src/BondMarket.sol:50-53, 86-103 (`removeIssuer`) |

### M-01: Bonds can never be redeemed; issuers can settle immediately and withdraw all buyer ETH

Severity: Medium. Location: src/BondMarket.sol:86-103, `settleMarket, withdraw`.

BondMarket has no redemption or maturity logic. BondToken.burn and setRedeemable exist, but the only owner of BondToken is BondMarket (Ownable(msg.sender) in the constructor) and BondMarket never calls setRedeemable or burn. An issuer can settle a market at any time, even seconds after purchases, and withdraw all proceeds, leaving buyers with tokens that carry no claim.

Recommendation: Add a maturity and a redeem path that burns bonds against escrowed funds, and restrict withdraw until obligations are covered.

### L-01: discountBps is not bounded: 10000 gives free bonds, above 10000 bricks the market

Severity: Low. Location: src/BondMarket.sol:55-79, 105-108, `createMarket, purchase, effectivePrice`.

createMarket accepts any discountBps. At 10000 the effective price is 0 and anyone can mint the whole capacity for free; above 10000, `10000 - m.discountBps` underflows and purchase/effectivePrice always revert.

Recommendation: require(discountBps < 10000) in createMarket.

### L-02: Per-unit rounding lets buyers underpay (zero price for small prices)

Severity: Low. Location: src/BondMarket.sol:78-79, `purchase`.

The discounted price is truncated per unit before multiplying by amount. When price*(10000-discountBps) < 10000 the price rounds to 0 and bonds are free; otherwise buyers underpay by up to `amount` wei (one rounding loss per unit).

Recommendation: Compute price * amount * (10000 - discountBps) / 10000, rounding up.

### L-03: Overpayment is not refunded

Severity: Low. Location: src/BondMarket.sol:79-81, `purchase`.

purchase accepts msg.value >= cost and credits the whole msg.value to proceeds. Any excess goes to the issuer.

Recommendation: Require exact payment or refund msg.value - cost.

### I-01: Removing an issuer does not affect its existing markets

Severity: Informational. Location: src/BondMarket.sol:50-53, 86-103, `removeIssuer`.

A removed issuer keeps selling, settling and withdrawing from markets it already created.

Recommendation: Check authorizedIssuers in purchase/withdraw if removal is meant to stop a market.

## fp-check: FALSE POSITIVE

- Reentrancy in purchase: BondToken is a trusted OZ ERC20 without hooks.
- Zero-check on _bondMarket: always address(this).

## fp-check summary

5 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Medium] M-01: Add a maturity and a redeem path that burns bonds against escrowed funds, and restrict withdraw until obligations are covered.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
