# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - swapWithPermit and multiHopSwap charge no fee, so users bypass the router fee](#m-01---swapwithpermit-and-multihopswap-charge-no-fee-so-users-bypass-the-router-fee) |
| M-02 | [[M-02] - accumulatedFees is a single counter across tokens, so collectFees withdraws the wrong token amount](#m-02---accumulatedfees-is-a-single-counter-across-tokens-so-collectfees-withdraws-the-wrong-token-amount) |
| L-01 | [[L-01] - swapWithPermit reverts when the permit was front-run, blocking the user's swap](#l-01---swapwithpermit-reverts-when-the-permit-was-front-run-blocking-the-users-swap) |
| L-02 | [[L-02] - swapWithPermit ignores the transferFrom return value](#l-02---swapwithpermit-ignores-the-transferfrom-return-value) |

The report contains 4 issues, with severity distribution 0 high, 2 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-logic-and-arithmetics-case-017`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `2m 30s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [M-01] - swapWithPermit and multiHopSwap charge no fee, so users bypass the router fee

Only swapExact deducts `amountIn * feeBps / 10000`. swapWithPermit and multiHopSwap pass the full amount to the DEX, so any user can avoid the protocol fee by using them (a one-element hop or a permit).

### Severity

- **Impact**: Medium: Protocol fee revenue is lost.
- **Likelihood**: High: Any user chooses the path.
- **Source nodes**: `dynamic:threat:fees:fee-bypass-paths`
- **Location**: `PermitSwapRouter.sol` lines 69-86, 105-122, `swapWithPermit, multiHopSwap`

### Proof of Concept

1. feeBps = 30.
2. User swaps 1000 A for B through multiHopSwap([A, B], 1000, ...): the full 1000 is swapped and accumulatedFees is unchanged.

### Remediation

Apply the same fee logic in every swap path.

## [M-02] - accumulatedFees is a single counter across tokens, so collectFees withdraws the wrong token amount

Fees from swaps of different tokenIn values are added into one accumulatedFees number. collectFees(token) transfers that total in the chosen token and resets the counter, so the owner either over-withdraws one token (mixing decimals) or the fees of other tokens become unrecoverable.

### Severity

- **Impact**: Medium: Fee accounting is wrong; fees are lost or over-collected.
- **Likelihood**: Medium: Whenever more than one input token is swapped.
- **Source nodes**: `dynamic:threat:fees:single-counter-any-token`
- **Location**: `PermitSwapRouter.sol` lines 36, 97-98, 128-133, `swapExact, collectFees`

### Proof of Concept

1. Swaps accrue 1e18 fee in WETH and 1e6 in USDC: accumulatedFees = 1e18 + 1e6.
2. Owner calls collectFees(USDC): transfer of 1e18+1e6 USDC units fails or takes unrelated balance; the WETH fee counter is gone.

### Remediation

Track fees per token.

## [L-01] - swapWithPermit reverts when the permit was front-run, blocking the user's swap

permit is called unconditionally. Anyone who copies the signature from the mempool and calls token.permit first consumes the nonce, and the router's permit call then reverts, so the swap fails.

### Severity

- **Impact**: Low: Griefing, no loss of funds.
- **Likelihood**: Medium: Any mempool observer.
- **Source nodes**: `dynamic:threat:permit:frontrun-dos`
- **Location**: `PermitSwapRouter.sol` lines 81, `swapWithPermit`

### Proof of Concept

1. User submits swapWithPermit.
2. Attacker front-runs token.permit with the same signature; the user's transaction reverts.

### Remediation

Wrap permit in try/catch and continue when the allowance is already sufficient.

## [L-02] - swapWithPermit ignores the transferFrom return value

Unlike swapExact and multiHopSwap, swapWithPermit does not check transferFrom's result. With a false-returning token, the router swaps tokens it already holds (for example accumulated fees) on behalf of a user who paid nothing.

### Severity

- **Impact**: Medium: Router-held tokens, including fees, can be swapped out to the caller.
- **Likelihood**: Low: Only with false-returning permit tokens.
- **Source nodes**: `dynamic:threat:token:unchecked-transferfrom`
- **Location**: `PermitSwapRouter.sol` lines 82-83, `swapWithPermit`

### Proof of Concept

1. Router holds 100 fee tokens of T, which returns false on failure.
2. Attacker calls swapWithPermit(T, ..., 100) without balance; the DEX swaps the router's 100 T and pays the attacker.

### Remediation

Check the return value (or use SafeERC20).

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Router never approves the DEX to pull input tokens | `undetermined` | Depends on the out-of-scope IDex implementation (pull vs push); no evidence either way. |

## Goal search coverage

- `dynamic:threat:fees:fee-bypass-paths`: 1 finding (promoted)
- `dynamic:threat:fees:single-counter-any-token`: 1 finding (promoted)
- `dynamic:threat:permit:frontrun-dos`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transferfrom`: 1 finding (promoted)
- `dynamic:threat:dex:missing-approval`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
