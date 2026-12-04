# ZeroSkills report: logic-and-arithmetics case-008

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/DEXRouter.sol`, `src/interfaces/IDEX.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `accumulatedFees`, `liquidityPairs` nested mapping writes. |
| symmetry-sniper | PASS | Three variants of the same swap entry (`swapExactTokensForTokens`, `swapWithPermit`, `swapWithPermitAndSig`) and the `accumulatedFees`/`collectFees` pair. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [M-1] `swapWithPermit` inverts the deadline check (symmetry-sniper, variant diff)

- File: `DEXRouter.sol`, lines 90-102, function `swapWithPermit`
- The other two variants require `block.timestamp <= deadline`. `swapWithPermit` requires `block.timestamp >= deadline` ("not ready").
- Impact: the swap can only execute after the user's deadline has passed and stays executable forever after, so a held transaction can be executed at any later time, defeating the deadline protection. A swap submitted before its deadline always reverts.
- Fix: `require(block.timestamp <= deadline, "expired")`.

### [M-2] `swapExactTokensForTokens` moves no tokens but books fees, and `collectFees` pays that number in any token (symmetry-sniper, fee/asset diff)

- File: `DEXRouter.sol`, lines 74-88 and 138-143, functions `swapExactTokensForTokens`, `collectFees`
- The function transfers nothing in or out, yet adds `amountIn - amountOut` to `accumulatedFees`. Anyone can call it with a huge `amountIn` to inflate `accumulatedFees` for free. `accumulatedFees` is a single number across all tokens, and `collectFees(token)` transfers it in whatever token the owner chooses.
- Impact: the fee ledger is meaningless; users' swaps return `amountOut` without delivering anything; `collectFees` either reverts (DoS for fee collection after a griefing call) or lets the owner take tokens held for other purposes.
- Fix: perform the transfers and keep fees per token.

### [M-3] `swapWithPermitAndSig` returns the input token to `to`, ignores `path`, and leaves the fee unaccounted (symmetry-sniper, variant diff)

- File: `DEXRouter.sol`, lines 104-124, function `swapWithPermitAndSig`
- It pulls `tokenIn` and transfers `amountOut` of the same `tokenIn` to `to`. `path` is only used in the event, and `tokenIn` need not equal `path[0]`. The fee stays in the router but is not added to `accumulatedFees`, so `collectFees` cannot account for it.
- Impact: users expecting a swap receive their own token less a fee; the emitted event reports a swap that did not happen; fees are stranded.

### [M-4] `permit` call is not wrapped, so a front-run permit blocks the swap (symmetry-sniper)

- File: `DEXRouter.sol`, line 118, function `swapWithPermitAndSig`
- Anyone who sees the transaction in the mempool can submit the same permit signature directly to the token. The router's `permit` call then reverts on the used nonce, and the whole swap reverts even though the allowance exists.
- Fix: `try permit(...) {} catch {}` and continue if the allowance is sufficient.

### [L-1] `swapWithPermit` hardcodes a 3 % fee and ignores `feeBps`

- File: `DEXRouter.sol`, line 99
- The quoted output is `amountIn * 97 / 100` regardless of the configured `feeBps` (capped at 10 %).
