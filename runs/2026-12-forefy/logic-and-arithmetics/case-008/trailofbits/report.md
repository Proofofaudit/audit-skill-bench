# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-008

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | DEXRouter.swapExactTokensForTokens, swapWithPermit, swapWithPermitAndSig |
| Role-restricted | DEXRouter.registerPair, collectFees, setFeeBps (owner) |
| Restricted (review required) | collectFees(token): pays the single accumulatedFees counter in any token chosen by the owner |
| Contract-only | none |

## Step 1: Slither (8 results, 100 detectors, 5 contracts)

Triage: timestamp comparisons on deadlines (TP for the inverted one, H-02), unused return of getReserves (informational), missing zero-checks, missing events, solc-version (informational).

## Step 2: Special features

No upgradeability. Not a token. Token integration: permit-based pull of tokenIn (EIP-2612); no actual pair interaction anywhere; fees tracked as one number for all tokens.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: swapExactTokensForTokens and swapWithPermit move no tokens. vars-and-auth: accumulatedFees is increased only by swapExactTokensForTokens, which receives nothing.

## Step 4: Security properties

- A swap delivers tokenOut (last path element) to `to`: violated in all three functions.
- accumulatedFees equals fee tokens actually received, per token: violated.
- A swap is executable only before its deadline: violated in swapWithPermit (inverted).
- Fees follow feeBps: violated in swapWithPermit (hard-coded 3%) and swapWithPermitAndSig (fee not recorded).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: the permit in swapWithPermitAndSig can be front-run (permit called by anyone with the same signature), making the swap revert (griefing). No oracle. Cryptography: permit relies on the token's EIP-2612.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | swapExactTokensForTokens moves no tokens but credits phantom fees that collectFees pays out | src/DEXRouter.sol:74-88, 138-143 (`swapExactTokensForTokens, collectFees`) |
| H-02 | High | swapWithPermit deadline check is inverted: only expired swaps succeed | src/DEXRouter.sol:90-102 (`swapWithPermit`) |
| M-01 | Medium | swapWithPermitAndSig returns the same token minus a fee instead of swapping along the path | src/DEXRouter.sol:104-124 (`swapWithPermitAndSig`) |
| L-01 | Low | Permit can be front-run to make swapWithPermitAndSig revert | src/DEXRouter.sol:118 (`swapWithPermitAndSig`) |
| L-02 | Low | Constructor does not bound feeBps | src/DEXRouter.sol:69-72 (`constructor`) |
| I-01 | Informational | accumulatedFees is a single counter for all tokens | src/DEXRouter.sol:34, 138-143 (`collectFees`) |

### H-01: swapExactTokensForTokens moves no tokens but credits phantom fees that collectFees pays out

Severity: High. Location: src/DEXRouter.sol:74-88, 138-143, `swapExactTokensForTokens, collectFees`.

The function never pulls amountIn or sends amountOut; it only adds amountIn - amountOut to accumulatedFees. Anyone can call it repeatedly with a huge amountIn to grow accumulatedFees, and collectFees(token) then transfers that amount of any token the router holds (for example tokens left in transit by swapWithPermitAndSig users) to the owner. Users relying on the function receive nothing.

Recommendation: Implement the swap (pull tokenIn, route through the registered pairs, send tokenOut) and track fees per token from received amounts.

### H-02: swapWithPermit deadline check is inverted: only expired swaps succeed

Severity: High. Location: src/DEXRouter.sol:90-102, `swapWithPermit`.

require(block.timestamp >= deadline) accepts calls only at or after the deadline, the opposite of the intent, so stale quotes are executed and fresh ones revert. The function also moves no tokens and uses a hard-coded 97% rate instead of feeBps.

Recommendation: require(block.timestamp <= deadline) and implement the transfer and fee consistently.

### M-01: swapWithPermitAndSig returns the same token minus a fee instead of swapping along the path

Severity: Medium. Location: src/DEXRouter.sol:104-124, `swapWithPermitAndSig`.

The function pulls tokenIn and sends amountOut of the same tokenIn back to `to`; `path` is only length-checked. Users pay a fee and receive no output token. The withheld fee is not added to accumulatedFees, so per-token fee accounting is wrong.

Recommendation: Route through the pairs to path[last]; record fees per token.

### L-01: Permit can be front-run to make swapWithPermitAndSig revert

Severity: Low. Location: src/DEXRouter.sol:118, `swapWithPermitAndSig`.

Anyone who sees the transaction can submit the same permit signature to the token first; the router's permit call then reverts (nonce used) and the swap fails.

Recommendation: Wrap permit in try/catch and continue if the allowance is already sufficient.

### L-02: Constructor does not bound feeBps

Severity: Low. Location: src/DEXRouter.sol:69-72, `constructor`.

setFeeBps caps the fee at 1000, but the constructor accepts any value; above 10000 every swap underflows and reverts.

Recommendation: Apply the same cap in the constructor.

### I-01: accumulatedFees is a single counter for all tokens

Severity: Informational. Location: src/DEXRouter.sol:34, 138-143, `collectFees`.

Fees in different tokens and decimals are summed into one number, so collectFees(token) cannot pay the right amount in any token.

Recommendation: Use mapping(address => uint256) fees per token.

## fp-check: FALSE POSITIVE

- Reentrancy: nonReentrant on all swap functions.

## fp-check summary

6 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Implement the swap (pull tokenIn, route through the registered pairs, send tokenOut) and track fees per token from received amounts.
2. [High] H-02: require(block.timestamp <= deadline) and implement the transfer and fee consistently.
3. [Medium] M-01: Route through the pairs to path[last]; record fees per token.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
