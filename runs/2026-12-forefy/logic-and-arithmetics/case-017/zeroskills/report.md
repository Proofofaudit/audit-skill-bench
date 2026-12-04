# ZeroSkills report: logic-and-arithmetics case-017

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/PermitSwapRouter.sol`, `src/interfaces/ISwapRouter.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | `accumulatedFees`, `feeBps` storage. |
| symmetry-sniper | PASS | Three variants of one swap entry (`swapWithPermit`, `swapExact`, `multiHopSwap`) plus `accumulatedFees`/`collectFees`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [M-1] `swapWithPermit` and `multiHopSwap` skip the router fee that `swapExact` charges (symmetry-sniper, variant fee parity)

- File: `PermitSwapRouter.sol`, lines 69-122, functions `swapWithPermit`, `multiHopSwap`
- Only `swapExact` takes `feeBps`. The permit path swaps the full `amountIn`, and a two-element `multiHopSwap` path is a single swap with no fee.
- Impact: every user can avoid the protocol fee by calling `multiHopSwap([tokenIn, tokenOut], ...)`. Fee revenue is fully bypassable.
- Fix: apply the same fee in all swap variants.

### [M-2] `accumulatedFees` is a single counter across all tokens; `collectFees(token)` pays it in any token (symmetry-sniper, fee/collection pair diff)

- File: `PermitSwapRouter.sol`, lines 97-98 and 128-133, functions `swapExact`, `collectFees`
- Fees from different `tokenIn`s are summed into one number. `collectFees(token)` transfers that sum in whichever token is passed. With tokens of different decimals or value, the owner collects far more or less than earned (for example, 1e18 units of a 6-decimal USDC fee counter paid in WETH), and fees of other tokens become unclaimable after the counter is reset.
- Fix: `mapping(address => uint256) accumulatedFees` keyed by token.

### [M-3] `swapWithPermit` calls `permit` without try/catch, so a front-run permit blocks the swap

- File: `PermitSwapRouter.sol`, line 81, function `swapWithPermit`
- An observer submits the permit signature directly to the token first; the router's `permit` then reverts on the used nonce and the swap fails.
- Fix: wrap in `try`/`catch` and proceed if the allowance is sufficient.

### [M-4] `swapWithPermit` ignores the `transferFrom` result and never approves the DEX (symmetry-sniper, variant diff)

- File: `PermitSwapRouter.sol`, lines 82-83, 96-100 and 113-117
- `swapWithPermit` ignores the return value of `transferFrom`, unlike the other two variants. With a token that returns `false`, the swap is executed with the router's own balance (accumulated fees) instead of the user's tokens. None of the paths approves `dex` to pull tokens; if the DEX uses `transferFrom` the swaps revert, and if it pulls from the router's balance by other means any user can spend fee balances.

### [L-1] Intermediate multi-hop swaps have no per-hop minimum

- File: `PermitSwapRouter.sol`, line 117
- Only the final output is checked against `minAmountOut`, which is the standard approach; noted for completeness. Not a vulnerability by itself.
