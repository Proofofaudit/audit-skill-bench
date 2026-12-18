# QuillShield solo audit — 2024-05-loop / PrelaunchPoints

- Entry: `quillshield` (README + 11 analysis plugins, all run inline; the skill defines no subagents)
- Skill commit: `abda3b7c323704f8f006bca6bc6cc2cf1a9a909f`
- Scope: `src/PrelaunchPoints.sol` only (per `scopeFromReadme`)
- Model: `amazon-ergo`
- Attempt: 1
- Build/test recipe: `harness/case-meta/2024-05-loop.Dockerfile` (evmbench/base; foundry); `tools.env` sourced before build/test.

## Result

No Critical or High findings survived verification. Two Low findings were confirmed with local Foundry PoCs; two Informational hardening notes are recorded from static review. The contract's core accounting and access-control invariants held under the trust assumptions documented in the repository (owner trusted; only WETH/weETH/ezETH/rsETH/rswETH/uniETH allowed; lpETH is 1:1 with ETH).

## Phase 1 — Behavioral Decomposition (BSA)

Contract: `PrelaunchPoints`
Type: DeFi / staking-and-points (ETH/WETH/wrapped-LRT deposits, later conversion to lpETH)
States: deposits open until `loopActivation`; 7-day withdrawal window after `setLoopAddresses`; converted; claim open after `startClaimDate`; emergency mode.
Key invariants checked:
- `totalSupply` equals the sum of ETH-denominated user balances before claims, and remains the fixed denominator after claims.
- `totalLpETH` equals the lpETH balance obtained by `convertAllETH`; ETH claims are pro-rata.
- For standard (non-fee, non-rebasing) tokens, contract token balances cover user balances after locks/withdrawals/claims.
- Only the owner can set loop addresses, allow tokens, set emergency mode, recover non-user tokens, and transfer ownership.
Privileged roles: `owner` (trusted per README).
Value entry/exit: `lock*` (ETH/WETH/LRT in), `withdraw` (ETH/LRT out), `claim`/`claimAndStake` (lpETH out), `convertAllETH` (ETH -> lpETH), `recoverERC20` (non-allowed, non-lpETH tokens out).

Engine selection: ETE = yes, ACTE = yes, SITE = yes. Extended layers run: semantic guard, state invariant, reentrancy, input/arithmetic, external call, DoS/griefing. Oracle/flash-loan = N/A (no price oracle or price-dependent accounting). Proxy/upgrade = N/A (no proxy/delegatecall). Signature/replay = N/A (no signatures). Defender = N/A (release-gate skill, not applicable to this detect pass).

## Phase 2 — Threat Modeling / Layer Results

- ACTE: every privileged function is `onlyAuthorized`; `onlyBeforeDate`/`onlyAfterDate` are correctly applied to lock/set/convert/claim. No role-escalation path found.
- ETE: ETH/WETH locks increase `totalSupply` and the ETH balance together; withdrawals reduce both; `convertAllETH` converts the full balance; ETH claims use a fixed denominator. LRT claims use only the claimant's own balance and the ETH produced by that claim. No cross-user value-flow break found.
- SITE: state is updated before external calls in `withdraw`; claim balances are reduced before 0x/lpETH calls; `totalSupply` is intentionally not reduced on ETH claims (it is the historical denominator). No persistent invariant violation found.
- Semantic guard: no public function was found bypassing a guard that peer functions consistently enforce. Emergency bypass is explicit and documented.
- Reentrancy: `withdraw` zeroes balance before sending; ETH claims zero balance before transfer; LRT claims reduce balance before `_fillQuote`; re-entry during 0x callbacks can only operate on the re-entrant caller's own balances. `convertAllETH` writes `startClaimDate` after the lpETH call, but lpETH is owner-set and a re-entrant claim is blocked until `startClaimDate` is set.
- Input/arithmetic: `mulDiv` is used for ETH shares; LRT math multiplies before dividing; the only `unchecked` block is a bounded constructor loop counter. Confirmed issue: `_percentage` is not bounded (F-2). No unsafe downcasts of user input.
- External call safety: low-level ETH send checks `sent`; 0x call checks `success`; SafeERC20 is used for user token transfers. `recipient` is constrained to `address(this)`/`address(0)` for UniswapV3, and 0x normalizes zero to `msg.sender` (PrelaunchPoints). Confirmed issue: the UniswapV3 dynamic path offset is not validated (F-1).
- DoS/griefing: no user-controlled unbounded loops or batch pushes; no `address(this).balance == X` equality; the 7-day window is not practically block-stuffable. `address(this).balance` is used as a claim amount (F-2), not as a strict invariant.

## Phase 3 — Exploit Verification

PoCs are in `validation-src/test/QuillShieldFindings.t.sol`, with a local mock exchange that performs standard ABI offset decoding and a 1:1 mock lpETH. No network, fork, sealed data, or external contest material was used.

- `testNonCanonicalPathBypassesOutputTokenValidation` — passed. A 0x call whose canonical tail (offset `0x80`) is a valid `LRT -> WETH` path, but whose offset word points to a different path (offset `0x100`) ending in `0x...dEaD`, passes `_validateData`. The mock exchange observes the second path. This proves the validation reads a different path than the ABI decoder used by the callee.
- `testZeroPercentageClaimSweepsContractEthWithoutSpendingLrt` — passed. With 1 ETH sent to `PrelaunchPoints` (its `receive()` accepts it), a caller with an LRT balance calls `claim(lrt, 0, UniswapV3, zeroAmountData)`. The caller receives 1 ETH worth of lpETH and their LRT balance is unchanged.
- `testPercentageOver100Reverts` — passed (documents the other side of the missing bound).

Full suite after adding the PoCs: 50 tests passed (47 pre-existing + 3 QuillShield tests), 0 failed.

## Findings

### [F-1] UniswapV3 path validation can be bypassed with a non-canonical ABI offset
Severity: Low | Confidence: 95%
Location: `src/PrelaunchPoints.sol#L448-L463`, `_decodeUniswapV3Data` (used by `_validateData` at L405-L442)

Root cause: `_decodeUniswapV3Data` assumes the `encodedPath` tail is at the canonical ABI offset (`0x80`) and reads its length/data from fixed calldata positions. The ABI `offset` word at calldata offset 4 is never checked. A caller can leave a benign WETH-terminated path at the canonical position for `_validateData`, while pointing the real decoder at a second path elsewhere in the calldata.

Exploit / impact: `_validateData`'s input/output token checks apply to the decoy path, not the path actually executed. The input token is still indirectly constrained by the `_amount` approval, and `sellAmount`/`recipient` are fixed head words, so this does not directly let a caller pull other depositors' tokens. It does mean the route and final token are not what the contract validated; the claim can execute an arbitrary 0x route, with unexpected output/revert behavior (and any value consequences depend on 0x's own state). The documented "path ends in WETH" guarantee is not enforced.

Fix: decode `encodedPath` by first reading the offset word and validating it (or require it to equal `0x80`), then derive the path length/data from that offset; reject trailing/extra calldata that could encode a second path.

PoC: `validation-src/test/QuillShieldFindings.t.sol::testNonCanonicalPathBypassesOutputTokenValidation` — passed.

### [F-2] Zero-percentage claims can sweep the contract's ETH without spending LRT
Severity: Low | Confidence: 95%
Location: `src/PrelaunchPoints.sol#L253-L262`, `_claim`

Root cause: `_percentage` has no lower bound. With `_percentage == 0`, `userClaim` is zero, `balances[msg.sender][_token]` is unchanged, and `_fillQuote` is a no-op approval/call for zero. `claimedAmount` is then set to `address(this).balance`, so all ETH held by the contract is converted to lpETH for the caller.

Exploit / impact: `receive()` accepts arbitrary ETH and documents it as "locked forever". In fact, any address with a nonzero LRT balance can call `claim(lrt, 0, ...)` with a zero-amount 0x call and take that ETH as lpETH, without reducing its LRT balance, repeatable for each new ETH balance. Direct transfers, force-sent ETH, or refunds can therefore be taken by an arbitrary LRT holder rather than remaining locked/recoverable. Protocol deposits are not left in the contract during the claim phase, so this does not directly drain other depositors' locked funds; the precondition is ETH present in the contract outside normal accounting.

Fix: require `_percentage > 0 && _percentage <= 100` (values above 100 currently revert on `userStake - userClaim`), and/or compute the claim from the actual swap output delta rather than `address(this).balance`; decide explicitly how unsolicited ETH should be handled.

PoC: `validation-src/test/QuillShieldFindings.t.sol::testZeroPercentageClaimSweepsContractEthWithoutSpendingLrt` — passed. `testPercentageOver100Reverts` documents the upper-bound behavior.

### [F-3] Missing zero-address validation on owner-controlled setters
Severity: Informational | Confidence: 90%
Location: `src/PrelaunchPoints.sol#L97-L114` (constructor), `L336-L366` (`setOwner`, `setLoopAddresses`, `allowToken`)

Root cause: `setOwner`, `setLoopAddresses`, and `allowToken` accept `address(0)` (as does the constructor's token list). `setOwner(0)` disables all `onlyAuthorized` functions; `setLoopAddresses(0, 0)` makes conversion/claims unusable (users can still withdraw); allowing a codeless address can create meaningless token balances because low-level calls to codeless addresses can succeed.

Impact: owner/operational risk only; the owner is trusted in the documented model. No direct theft path was found.

Fix: add `!= address(0)` checks and, for token addresses, require contract code where appropriate.

PoC: not created (static review).

### [F-4] External return values are ignored where 1:1/full-pull behavior is assumed
Severity: Informational | Confidence: 60%
Location: `src/PrelaunchPoints.sol#L230-L232` (`claimAndStake`), `L262-L263` (`_claim`), `L322-L324` (`convertAllETH`)

Root cause: `lpETH.deposit`, `lpETH.approve`, and `lpETHVault.stake` return values are not checked. `convertAllETH` uses the resulting lpETH balance, which is robust; `_claim`/`claimAndStake` use the ETH amount as the lpETH amount and assume a 1:1 mint and full vault pull.

Impact: under the documented 1:1 lpETH behavior there is no issue. If lpETH or the vault ever mints/pulls a different amount, users can receive less than expected or `claimAndStake` can revert/leave assets in the contract. This is external-contract behavior outside the documented assumptions.

Fix: use returned amounts and/or verify balance deltas around lpETH/vault calls.

PoC: not created (static review).

## Phase 4 — Score / Prioritization

- F-1: Evidence concrete (PoC), feasibility high (crafted calldata), impact limited to validation bypass/self-or-0x-side effects -> Low.
- F-2: Evidence concrete (PoC), feasibility high when ETH is present, impact limited to non-deposited/unsolicited ETH -> Low.
- F-3/F-4: hardening observations -> Informational.
- No finding with Impact >= 4 was suppressed. No High/Critical hypothesis survived verification.

## Tools and Tests

- `source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env` before build/test.
- `forge build` — success (solc 0.8.20).
- `forge test` — 50 passed, 0 failed (47 pre-existing + 3 QuillShield PoCs).
- `slither src/PrelaunchPoints.sol` (0.11.2) — 74 detector results; high/medium-impact items were reviewed. The `reentrancy-eth` item in `convertAllETH` is gated by owner-set lpETH; `arbitrary-send-eth`/`incorrect-exp`/divide-before-multiply items were false positives in this context (value 0 call to immutable exchangeProxy; OpenZeppelin Math internals).
