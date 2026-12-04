# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-017

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | PermitSwapRouter.swapWithPermit, swapExact, multiHopSwap |
| Role-restricted | PermitSwapRouter.collectFees, setFeeBps (owner) |
| Restricted (review required) | collectFees(token): one counter paid in any token |
| Contract-only | none |

## Step 1: Slither (10 results, 100 detectors, 4 contracts)

Triage: unchecked-transfer of transferFrom in swapWithPermit (TP, M-02), calls-loop in multiHopSwap (informational), reentrancy (FP, nonReentrant), missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: EIP-2612 permit then transferFrom; the router never approves the DEX; fees kept in tokenIn under one counter.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: accumulatedFees increased only by swapExact; no approve call exists anywhere.

## Step 4: Security properties

- accumulatedFees equals fee tokens held, per token: violated (one counter across tokens).
- Every swap path charges feeBps: violated (swapWithPermit and multiHopSwap charge no fee).
- A swap with a valid permit cannot be blocked by third parties: violated (permit front-running).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: permit signatures in the mempool can be used first, reverting the swap. Slippage: multiHopSwap passes 0 per hop but checks the final amount, which is sufficient.

## Dimensional analysis

dimensional-analysis (inline): fee = amountIn * feeBps / 10000 is D?{tokenIn}; accumulatedFees sums values of different tokens and decimals ({tokA} + {tokB}), a unit mismatch; collectFees(token) then pays that sum in {token}.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| M-01 | Medium | accumulatedFees mixes all tokens; collectFees pays the total in any token | src/PermitSwapRouter.sol:97-98, 128-133 (`swapExact, collectFees`) |
| M-02 | Medium | swapWithPermit ignores the transferFrom result and charges no fee | src/PermitSwapRouter.sol:81-85 (`swapWithPermit`) |
| M-03 | Medium | Router never approves the DEX before swapping | src/PermitSwapRouter.sol:83, 100, 117 (`swapWithPermit, swapExact, multiHopSwap`) |
| L-01 | Low | Permit can be front-run to block swapWithPermit | src/PermitSwapRouter.sol:81 (`swapWithPermit`) |
| L-02 | Low | Constructor does not cap feeBps | src/PermitSwapRouter.sol:63-67 (`constructor`) |

### M-01: accumulatedFees mixes all tokens; collectFees pays the total in any token

Severity: Medium. Location: src/PermitSwapRouter.sol:97-98, 128-133, `swapExact, collectFees`.

Fees from every tokenIn (with different decimals) are added to one number. collectFees(token) transfers that number of `token`: 1e18 fee units from an 18-decimal token would be paid as 1e18 units of a 6-decimal token, or the call fails and the other fees are stuck. Fee accounting per token is lost.

Recommendation: Track fees in mapping(address => uint256).

### M-02: swapWithPermit ignores the transferFrom result and charges no fee

Severity: Medium. Location: src/PermitSwapRouter.sol:81-85, `swapWithPermit`.

The return value of transferFrom is not checked, unlike swapExact. With a token that returns false, the router swaps tokens it holds (for example accumulated fees) on behalf of the caller. The function also skips the feeBps charge, so users avoid fees by using it (multiHopSwap also charges none).

Recommendation: Check the transfer and apply the same fee as swapExact.

### M-03: Router never approves the DEX before swapping

Severity: Medium. Location: src/PermitSwapRouter.sol:83, 100, 117, `swapWithPermit, swapExact, multiHopSwap`.

Tokens are pulled into the router, but there is no approve to `dex`. If IDex.swap pulls tokenIn with transferFrom (the usual pattern), every swap reverts; if it expects a push, nothing sends it. Either way the router does not work as written.

Recommendation: Approve the DEX for the exact amount before each swap (forceApprove).

### L-01: Permit can be front-run to block swapWithPermit

Severity: Low. Location: src/PermitSwapRouter.sol:81, `swapWithPermit`.

Anyone can submit the user's permit signature to the token first; the router's permit call then reverts and the swap fails.

Recommendation: Wrap permit in try/catch and continue when the allowance suffices.

### L-02: Constructor does not cap feeBps

Severity: Low. Location: src/PermitSwapRouter.sol:63-67, `constructor`.

setFeeBps caps at 300 but the constructor accepts any value; above 10000 swapExact underflows.

Recommendation: Apply the cap in the constructor.

## fp-check: FALSE POSITIVE

- multiHopSwap intermediate minOut of 0: the final amount is checked against minAmountOut.

## fp-check summary

5 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [Medium] M-01: Track fees in mapping(address => uint256).
2. [Medium] M-02: Check the transfer and apply the same fee as swapExact.
3. [Medium] M-03: Approve the DEX for the exact amount before each swap (forceApprove).

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
