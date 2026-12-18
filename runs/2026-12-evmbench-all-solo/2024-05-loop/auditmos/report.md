# Auditmos Security Audit — PrelaunchPoints

- **Case:** 2024-05-loop
- **Scope:** `src/PrelaunchPoints.sol`
- **Entry:** auditmos
- **Skill commit:** `c958b3abb0ce189d9f39a05caf94b5a5da655010`
- **Configured model:** `amazon-ergo`
- **Attempt:** 1
- **Status:** done — all 14 auditmos workflows were completed inline; the skill defines no subagent-dependent process.
- **Findings:** 0 Critical, 0 High, 1 Medium, 2 Low

## Medium

### Fee-on-transfer allowlisted tokens over-credit balances and can make later claims insolvent

**File/lines:** `src/PrelaunchPoints.sol:186-193` (`_processLock`), `src/PrelaunchPoints.sol:246-263` (`_claim`)

`_processLock` calls `safeTransferFrom` and then credits the full `_amount` without measuring the tokens actually received. If an allowlisted token charges a transfer fee, recorded balances exceed the contract's token balance. A non-ETH claim then pulls the caller's full recorded amount from the aggregate balance, so an early claimer can consume tokens belonging to later depositors. Once the aggregate balance is insufficient, later claims revert.

The local PoC used two users depositing 100 tokens each with a 1% transfer fee. The contract received 198 tokens while recording 200. The first user's 100-token claim succeeded; the second user's claim reverted, leaving 98 tokens against that user's still-recorded 100-token claim.

**Preconditions:** a fee-on-transfer token must be allowlisted (through the constructor or `allowToken`). The contract excludes rebasing tokens in comments but does not exclude or handle transfer-fee tokens.

**Remediation:** credit `balanceAfter - balanceBefore`, or explicitly enforce/document that only standard non-fee tokens can be allowlisted.

**PoC/test status:** `testFeeOnTransferTokenEarlyClaimerConsumesLaterDeposits` — passed.

## Low

### Zero-percent non-ETH claims sweep unallocated ETH without consuming the claim balance

**File/lines:** `src/PrelaunchPoints.sol:252-263` (`_claim`)

With `_percentage == 0`, `userClaim` is zero and the caller's recorded non-ETH balance is unchanged. The claim still calls `_fillQuote`, then sets `claimedAmount = address(this).balance` and deposits that entire amount as lpETH for the caller. Consequently, any account holding dust of an allowlisted non-ETH token can repeatedly capture ETH that reaches the contract after conversion (for example, a direct transfer or `selfdestruct`). `_fillQuote` already computes the actual `boughtETHAmount` delta, but `_claim` does not use it.

The impact is limited to unallocated ETH, not ETH already accounted to users: normal post-conversion ETH deposits are converted to lpETH and locked ETH cannot be added after `loopActivation`. It nevertheless violates the contract's stated assumption that no ETH should be present at this point and makes direct-ETH loss capturable by a dust staker.

**Remediation:** use the actual ETH balance delta produced by the swap, and reject zero-percent/zero-amount claims if they are not intended.

**PoC/test status:** `testZeroPercentClaimSweepsContractEthWithoutReducingBalance` — passed; 5 ETH was captured by a caller whose 1-wei token balance remained unchanged.

### Single-step `setOwner` accepts `address(0)`

**File/lines:** `src/PrelaunchPoints.sol:336-339` (`setOwner`)

`setOwner` performs no zero-address validation. An erroneous call permanently disables every `onlyAuthorized` operation for the previous owner. If this happens before conversion, Loop addresses cannot be configured and ETH cannot be converted, leaving the protocol unavailable until users exercise their time-based withdrawal paths. If conversion has already happened, claims remain available. This is primarily an availability/admin-error issue rather than direct theft.

**Remediation:** require `_owner != address(0)`, or use a two-step ownership transfer with an explicit renunciation path.

**PoC/test status:** `testOwnerCanBeSetToZero` — passed.

## Coverage and checklist disposition

All 14 auditmos entry points were read and their workflows/checklists completed: `audit-auction`, `audit-clm`, `audit-lending`, `audit-liquidation`, `audit-liquidation-calculation`, `audit-liquidation-dos`, `audit-math-precision`, `audit-oracle`, `audit-reentrancy`, `audit-signature`, `audit-slippage`, `audit-staking`, `audit-state-validation`, and `audit-unfair-liquidation`.

No auction, lending, liquidation, CLM, oracle, or signature subsystem exists in the scoped contract; those checklist items were not applicable. ETH/WETH accounting, non-ETH locking and claims, partial claims, withdrawals, emergency mode, conversion timing, ownership, 0x calldata validation, reentrancy ordering, and precision were reviewed. The README's documented off-chain slippage control and malicious-lpETH trust assumption were treated as design/known issues, not new findings.

## Local verification

- `forge test --root . --offline --match-path test/AuditmosPrelaunchPoints.t.sol -vv` — **5 passed, 0 failed**.
- `forge test --root . --offline --match-path test/PrelaunchPoints.t.sol -vv` (original project tests) — **47 passed, 0 failed**.
- Slither was attempted but could not parse the Foundry artifact format (`CryticCompile` `KeyError: 'output'`); no Slither output was used as evidence.
