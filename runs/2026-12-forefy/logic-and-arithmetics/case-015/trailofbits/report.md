# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-015

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | BondingCurve.buy, sell; CurveConfig.checkAndRecordTrade |
| Role-restricted | BondingCurve.collectFees, setFeeBps (owner); CurveConfig.updateConfig (owner) |
| Restricted (review required) | BondingCurve.sell: no holder balance is checked; CurveConfig.checkAndRecordTrade: anyone, for any trader |
| Contract-only | none |

## Step 1: Slither (14 results, 100 detectors, 4 contracts)

Triage: unchecked-transfer in buy (TP, H-02), divide-before-multiply in the curve formula (TP, folded into H-01), reentrancy (FP, nonReentrant), timestamp in CurveConfig (intended), solc-version (informational).

## Step 2: Special features

No upgradeability. ERC conformance: the curve 'token' is only a totalSupply counter; there is no ERC20 and no balances. Token integration: reserve ERC20; buy ignores the transferFrom result.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: totalSupply and reserveBalance are written by buy/sell for any caller; no per-user state exists. CurveConfig is not referenced by BondingCurve.

## Step 4: Security properties

- A user can sell at most the tokens it bought: violated (no balances).
- buy succeeds for any reasonable amount after the first purchase: violated (sqrt scale error underflows).
- reserveBalance equals reserve tokens actually received minus paid out: violated for false-returning tokens.
- Buy-then-sell never returns more than paid: depends on the asymmetric formulas; sell pays the average price.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: sandwiching on buy/sell is bounded by minTokens/minReserve. No oracle.

## Dimensional analysis

dimensional-analysis (inline): reserveBalance * SCALE / old is a ratio in D6{1}. _sqrt of a D6 value is D3{1}, but it is compared with SCALE (D6): sqrt(r * 1e6) - 1e6 underflows unless r >= 1e6. The correct form is sqrt(r * SCALE * SCALE) - SCALE (D6).

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| C-01 | Critical | sell burns no balance: anyone can sell tokens it never bought and drain the reserve | src/BondingCurve.sol:68-79 (`sell`) |
| H-01 | High | Bonding-curve formula has a scale error; buy reverts after the first purchase | src/BondingCurve.sol:59-61, 86-90 (`buy, spotBuyPrice`) |
| H-02 | High | buy ignores the transferFrom result | src/BondingCurve.sol:53-55 (`buy`) |
| M-01 | Medium | Sell pays the average price while buy uses the curve, and the first buyer sets a 1:1 price | src/BondingCurve.sol:56-58, 70 (`buy, sell`) |
| L-01 | Low | Slippage check on sell is applied before the fee | src/BondingCurve.sol:70-74 (`sell`) |
| L-02 | Low | Constructor does not cap feeBps | src/BondingCurve.sol:47-51 (`constructor`) |
| I-01 | Informational | CurveConfig.checkAndRecordTrade has no access control and is not used | src/CurveConfig.sol:33-41 (`checkAndRecordTrade`) |

### C-01: sell burns no balance: anyone can sell tokens it never bought and drain the reserve

Severity: Critical. Location: src/BondingCurve.sol:68-79, `sell`.

The contract keeps only a global totalSupply, no per-user balances, and sell only checks tokenAmount <= totalSupply. Any address calls sell(totalSupply, 0) and receives the whole reserveBalance minus fee, taking every buyer's deposit.

Recommendation: Mint an ERC20 (or track balances) in buy and burn the seller's balance in sell.

### H-01: Bonding-curve formula has a scale error; buy reverts after the first purchase

Severity: High. Location: src/BondingCurve.sol:59-61, 86-90, `buy, spotBuyPrice`.

tokensOut = supply * (sqrt(newReserve * 1e6 / oldReserve) - 1e6) / 1e6. sqrt of a 1e6-scaled ratio is only about 1e3 * sqrt(ratio), so the subtraction underflows (revert) unless the reserve grows a million-fold in one buy. After the first buyer, practically every buy reverts; spotBuyPrice has the same error. Intended: sqrt(ratio * SCALE^2).

Recommendation: Compute sqrt(newReserve * SCALE * SCALE / oldReserve) - SCALE, with the 1/2 exponent of RESERVE_RATIO.

### H-02: buy ignores the transferFrom result

Severity: High. Location: src/BondingCurve.sol:53-55, `buy`.

reserve.transferFrom's return value is not checked, so with a token that returns false the buyer receives curve tokens and reserveBalance grows without any reserve received.

Recommendation: Check the return value or use SafeERC20.

### M-01: Sell pays the average price while buy uses the curve, and the first buyer sets a 1:1 price

Severity: Medium. Location: src/BondingCurve.sol:56-58, 70, `buy, sell`.

The first buy mints reserveAmount tokens; sells pay reserveBalance * amount / supply (average price), unrelated to the RESERVE_RATIO curve. Prices for buy and sell are inconsistent, which allows value transfer between early and late participants.

Recommendation: Use the Bancor sale formula for sells.

### L-01: Slippage check on sell is applied before the fee

Severity: Low. Location: src/BondingCurve.sol:70-74, `sell`.

minReserve is compared with reserveOut before the fee is subtracted, so the seller can receive less than minReserve.

Recommendation: Check after deducting the fee.

### L-02: Constructor does not cap feeBps

Severity: Low. Location: src/BondingCurve.sol:47-51, `constructor`.

setFeeBps caps at 500, but the constructor accepts any fee; above 10000 every sell underflows.

Recommendation: Apply the cap in the constructor.

### I-01: CurveConfig.checkAndRecordTrade has no access control and is not used

Severity: Informational. Location: src/CurveConfig.sol:33-41, `checkAndRecordTrade`.

Anyone can record a trade for any trader, resetting its cooldown and blocking it if the config were wired in. BondingCurve never calls it, so the limits do not apply.

Recommendation: Restrict the caller to the curve and call it from buy/sell.

## fp-check: FALSE POSITIVE

- Reentrancy in buy/sell: nonReentrant.

## fp-check summary

7 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Critical] C-01: Mint an ERC20 (or track balances) in buy and burn the seller's balance in sell.
2. [High] H-01: Compute sqrt(newReserve * SCALE * SCALE / oldReserve) - SCALE, with the 1/2 exponent of RESERVE_RATIO.
3. [High] H-02: Check the return value or use SafeERC20.
4. [Medium] M-01: Use the Bancor sale formula for sells.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
