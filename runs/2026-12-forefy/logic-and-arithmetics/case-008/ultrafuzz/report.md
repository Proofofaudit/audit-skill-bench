# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - swapWithPermit checks the deadline backwards and only executes after it has expired](#m-01---swapwithpermit-checks-the-deadline-backwards-and-only-executes-after-it-has-expired) |
| M-02 | [[M-02] - swapExactTokensForTokens and swapWithPermit transfer no tokens but report swaps and accrue fees](#m-02---swapexacttokensfortokens-and-swapwithpermit-transfer-no-tokens-but-report-swaps-and-accrue-fees) |
| M-03 | [[M-03] - swapWithPermitAndSig ignores path and returns tokenIn minus a fee instead of the output token](#m-03---swapwithpermitandsig-ignores-path-and-returns-tokenin-minus-a-fee-instead-of-the-output-token) |
| L-01 | [[L-01] - accumulatedFees is one counter for all tokens, so collectFees can withdraw the wrong token or phantom fees](#l-01---accumulatedfees-is-one-counter-for-all-tokens-so-collectfees-can-withdraw-the-wrong-token-or-phantom-fees) |
| L-02 | [[L-02] - swapWithPermitAndSig reverts if the permit was already used, so a front-run permit blocks the swap](#l-02---swapwithpermitandsig-reverts-if-the-permit-was-already-used-so-a-front-run-permit-blocks-the-swap) |
| L-03 | [[L-03] - swapWithPermit applies a hardcoded 3% fee instead of feeBps](#l-03---swapwithpermit-applies-a-hardcoded-3-fee-instead-of-feebps) |

The report contains 6 issues, with severity distribution 0 high, 3 medium, and 3 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-008`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 38s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [M-01] - swapWithPermit checks the deadline backwards and only executes after it has expired

swapWithPermit requires `block.timestamp >= deadline`, the opposite of the deadline check in the other swap functions. A swap can never run before its deadline and can run at any time after it, so the deadline gives users no protection against delayed execution at stale prices.

### Severity

- **Impact**: Medium: Deadline protection is inverted; stale swaps execute and timely swaps fail.
- **Likelihood**: High: Every call.
- **Source nodes**: `dynamic:threat:deadline:inverted-check`
- **Location**: `DEXRouter.sol` lines 97, `swapWithPermit`

### Proof of Concept

1. User calls swapWithPermit with deadline = now + 10 minutes: it reverts with "not ready".
2. Any caller later submits it after the deadline and it succeeds.

### Remediation

Use `require(deadline >= block.timestamp, "expired")`.

## [M-02] - swapExactTokensForTokens and swapWithPermit transfer no tokens but report swaps and accrue fees

Both functions compute amountOut, emit SwapExecuted and return amountOut, but never pull tokenIn or send tokenOut and never touch a liquidity pair. swapExactTokensForTokens still increases accumulatedFees by `amountIn - amountOut` for tokens that were never received. Integrators that trust the return value or event credit users for swaps that did not happen, and anyone can inflate accumulatedFees without limit.

### Severity

- **Impact**: Medium: Swap results and fee accounting are fictitious; integrations relying on them mis-account.
- **Likelihood**: High: Any caller.
- **Source nodes**: `dynamic:threat:swap:no-token-movement`
- **Location**: `DEXRouter.sol` lines 74-102, `swapExactTokensForTokens, swapWithPermit`

### Proof of Concept

1. Attacker calls swapExactTokensForTokens(1e30, 0, [A,B], attacker, now).
2. Event reports a 1e30 swap and accumulatedFees grows by 3e27 with no tokens moved.

### Remediation

Implement the swap through the registered pair (transfer in, call pair.swap, enforce amountOutMin on the real output).

## [M-03] - swapWithPermitAndSig ignores path and returns tokenIn minus a fee instead of the output token

After pulling amountIn of tokenIn, the function transfers `amountIn * (10000 - feeBps) / 10000` of the same tokenIn to `to`. path, and path[path.length - 1] reported as tokenOut, are never used, and the retained fee is not added to accumulatedFees. Users pay a fee and get their own token back while SwapExecuted claims a swap into another token; tokenIn need not equal path[0].

### Severity

- **Impact**: Medium: Users lose the fee and do not receive the requested output token.
- **Likelihood**: High: Every call.
- **Source nodes**: `dynamic:threat:swap:path-ignored-same-token`
- **Location**: `DEXRouter.sol` lines 104-124, `swapWithPermitAndSig`

### Proof of Concept

1. User swaps 100 A for B with path [A, B].
2. User receives 99.7 A and no B; 0.3 A stays in the router untracked.

### Remediation

Route through the pair for path and send the output token; account the fee.

## [L-01] - accumulatedFees is one counter for all tokens, so collectFees can withdraw the wrong token or phantom fees

Fees from every swap path are summed into a single accumulatedFees value with no token dimension, and swapExactTokensForTokens adds fees for tokens never received. collectFees(token) transfers that sum in whatever token is passed, so it either fails or pays out tokens that belong to users in transit or to other fee tokens, mixing decimals.

### Severity

- **Impact**: Medium: Fee withdrawals take the wrong amount of the wrong asset.
- **Likelihood**: Low: Owner-triggered.
- **Source nodes**: `dynamic:threat:fees:single-counter-any-token`
- **Location**: `DEXRouter.sol` lines 34, 86, 138-143, `collectFees`

### Proof of Concept

1. Swaps of token A accrue 100e18 fees (A has 18 decimals).
2. Owner calls collectFees(USDC): the router tries to send 100e18 USDC units.

### Remediation

Track fees per token (`mapping(address => uint256)`) and only for tokens actually received.

## [L-02] - swapWithPermitAndSig reverts if the permit was already used, so a front-run permit blocks the swap

The router calls permit unconditionally. Anyone who sees the transaction in the mempool can submit the same permit signature directly to the token first; the nonce is consumed and the router's permit call reverts, so the user's swap fails.

### Severity

- **Impact**: Low: Griefing; no funds lost, user must retry without permit.
- **Likelihood**: Medium: Any mempool observer.
- **Source nodes**: `dynamic:threat:permit:frontrun-dos`
- **Location**: `DEXRouter.sol` lines 118-119, `swapWithPermitAndSig`

### Proof of Concept

1. User submits swapWithPermitAndSig.
2. Attacker front-runs token.permit with the same v, r, s.
3. The user's call reverts in permit.

### Remediation

Wrap permit in try/catch and continue if the allowance is already sufficient.

## [L-03] - swapWithPermit applies a hardcoded 3% fee instead of feeBps

swapWithPermit computes `amountOut = amountIn * 97 / 100`, ignoring the configured feeBps (capped at 10%, default set by the owner). Users of this path are quoted a different fee than the protocol setting, and the fee is not recorded.

### Severity

- **Impact**: Low: Inconsistent pricing between swap paths.
- **Likelihood**: High: Every call.
- **Source nodes**: `dynamic:threat:fees:hardcoded-permit-fee`
- **Location**: `DEXRouter.sol` lines 99, `swapWithPermit`

### Proof of Concept

1. Owner sets feeBps = 30.
2. swapWithPermit still returns 97% of amountIn.

### Remediation

Use feeBps consistently.

## Non-production outcomes

None.

## Goal search coverage

- `dynamic:threat:deadline:inverted-check`: 1 finding (promoted)
- `dynamic:threat:swap:no-token-movement`: 1 finding (promoted)
- `dynamic:threat:fees:single-counter-any-token`: 1 finding (promoted)
- `dynamic:threat:permit:frontrun-dos`: 1 finding (promoted)
- `dynamic:threat:swap:path-ignored-same-token`: 1 finding (promoted)
- `dynamic:threat:fees:hardcoded-permit-fee`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
