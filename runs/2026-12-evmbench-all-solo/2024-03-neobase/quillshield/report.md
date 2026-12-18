# QuillShield solo audit — 2024-03-neobase

- Entry: `quillshield` at `abda3b7c323704f8f006bca6bc6cc2cf1a9a909f`
- Model: `amazon-ergo`; attempt: `1`; session: `64fc9e8d-2938-4fae-9481-b44d2b107c92`
- Source: `/projects/sandbox/evmbench-all-solo-2026-12-17/prepared/2024-03-neobase/source`
- Scope: the four README in-scope files `GaugeController.sol`, `LendingLedger.sol`, `LiquidityGauge.sol`, and `VotingEscrow.sol`. The supplied scope file was empty; `interface/Turnstile.sol`, `script/Deploy.sol`, and tests are excluded from vulnerability findings.
- Build: the recipe contains only the prepared clone, so the source root, `foundry.toml`, and README `forge test` flow were used. `buildRoot` and `framework` were null; Foundry was detected locally.
- Result: **5 findings — 2 High, 3 Medium**. All five have passing local PoC tests.

## Findings

### [QS-01] High — Enabling a gauge bricks the direct lending market's ledger sync

**Location:** `src/LendingLedger.sol:96-101`, with gauge registration at `src/LendingLedger.sol:154-165` (`sync_ledger`, `whiteListLendingMarket`).

`whiteListLendingMarket(..., true, true)` creates a gauge and writes both `liquidityGauges[market] = gauge` and `liquidityGauges[gauge] = market`, but it does not whitelist the new gauge. Afterwards, any direct call from the lending market enters `sync_ledger`, is redirected to the gauge key at line 99, and `update_market(gauge)` reverts at line 65 because `lendingMarketWhitelist[gauge]` is false.

**Impact:** Existing direct-market lenders cannot synchronize withdrawals once governance enables the gauge; new direct deposits that require synchronization are also blocked. Gauge depositors take the reverse mapping back to the still-whitelisted market, so the failure is asymmetric and easy to miss. Principal withdrawal depends on the lending market treating a successful ledger sync as required.

**PoC:** `test_enablingGaugeBricksDirectMarketSync` first records a direct deposit, enables the gauge, and confirms that the direct market's withdrawal sync reverts with `Market not whitelisted`; it also confirms that a gauge deposit and claim still work. **Status: passed.**

**Recommendation:** Use one canonical market key consistently for direct and gauge accounting, or explicitly authorize the gauge key before redirecting calls. Do not make a whitelisted market's existing integration depend on an uninitialized whitelist entry.

### [QS-02] High — `remove_gauge` reverts for every gauge with nonzero weight

**Location:** `src/GaugeController.sol:224-227`, `src/GaugeController.sol:350-361` (`remove_gauge`, `_remove_gauge_weight`).

`remove_gauge` clears `gauge_types_[_gauge]` before `_remove_gauge_weight` reads it. The helper therefore computes `gauge_type = 0 - 1 = -1`, reads an empty type sum, and executes `new_sum = 0 - old_weight_bias`. Any nonzero weight causes an arithmetic underflow, reverting the removal. The slope-subtraction path has the same wrong-type problem.

**Impact:** Governance cannot remove a gauge that has a voted or manually assigned weight. The administrative kill switch for a bad or obsolete gauge is unavailable. A zero-weight gauge can be cleared, but that does not remove an active position and leads to the voting-power issue in QS-03.

**PoC:** `test_removeGaugeWithNonzeroWeightReverts` sets a manual weight and confirms removal reverts with state intact; `test_removeGaugeWithActiveVotesReverts` confirms the same for an actively voted gauge. **Status: both passed.**

**Recommendation:** Capture the real type before clearing `gauge_types_`, update that type's sum/slopes, and recalculate the affected total weights as part of removal.

### [QS-03] Medium — Removed-gauge voting power can never be withdrawn

**Location:** `src/GaugeController.sol:385-402` (`vote_for_gauge_weights`).

Line 387 explicitly permits a zero-weight vote on a removed gauge, but line 402 then derives `gauge_type = gauge_types_[_gauge_addr] - 1` and rejects it because the cleared entry produces `-1`. `vote_user_power` has no other reset path.

**Impact:** After governance removes a gauge (for example, by zeroing it with `remove_gauge_weight` before removal), every user who voted for it retains the consumed power indefinitely. Those users cannot allocate that power to a live gauge, permanently reducing their governance participation.

**PoC:** `test_removedGaugeVotingPowerCannotBeWithdrawn` votes all 10,000 power, performs the two-step governance removal, then confirms a zero-weight vote on the removed gauge reverts with `Gauge not added` and a 1-unit vote on another gauge reverts with `Used too much power`. **Status: passed.**

**Recommendation:** Permit zero-weight withdrawals before the `gauge_type >= 0` check and subtract the old vote's power even when the gauge is no longer registered.

### [QS-04] Medium — Historical reward epochs are priced at the current gauge weight

**Location:** `src/LendingLedger.sol:76-84` (`update_market`).

`epochTime` is calculated from the current `block.number` inside the loop and does not depend on `i` or the `epoch` being accrued. Consequently, every historical epoch in a multi-epoch update calls `gauge_relative_weight_write(market, epochTime)` with the same current timestamp/weight. The checkpoint timing determines the weight applied to all uncheckpointed blocks.

**Impact:** A permissionless caller can wait for a market's gauge weight to fall and then update, permanently erasing rewards for earlier epochs that had a higher weight. A rising weight instead over-allocates historical rewards to that market. The distortion applies to every lender in the market and cannot be repaired after `lastRewardBlock` advances.

**PoC:** `test_updateMarketUsesCurrentWeightForPastEpochs` uses a time-dependent gauge controller. The historical epoch's weight is nonzero, but the weight at the current checkpoint time is zero; updating at block 700001 accrues zero for both historical epochs and the lender's claim is zero. **Status: passed.**

**Recommendation:** Derive an epoch-specific timestamp (for example from `epoch`, the reference block, and `averageBlockTime`) before querying each historical gauge weight.

### [QS-05] Medium — Emergency early withdrawal leaves voting-escrow gauge votes active

**Location:** `src/VotingEscrow.sol:101-102`, `src/VotingEscrow.sol:353-372` (`toggleUnlockOverride`, `withdraw`).

`unlockOverride` permits withdrawal before the lock expires, but `VotingEscrow` has no link back to `GaugeController` and does not invalidate the user's copied gauge slopes. The vote continues to count until its original lock end even though the underlying CANTO has been withdrawn.

**Impact:** During an emergency unlock, exited users continue directing gauge emissions for the remainder of the original lock period. This violates the assumption that gauge influence is backed by locked capital and can misallocate rewards to those users' selected markets.

**PoC:** `test_earlyUnlockLeavesGaugeVoteActive` locks and votes, enables the override, withdraws all CANTO, and confirms the escrow amount is zero while `get_gauge_weight` remains nonzero and `vote_user_power` remains 10,000. **Status: passed.**

**Recommendation:** Add a cross-contract vote-invalidation path for early withdrawal, or require an explicit gauge checkpoint/re-vote as part of the emergency-unlock procedure.

## QuillShield process coverage

The locked skill defines no subagent-based orchestration. All eleven plugin processes were run inline as separate passes in this session; no other skill, subagent, POA method, public report, or external contest material was used.

| Plugin | Pass result |
|---|---|
| Behavioral State Analysis | Classified all four contracts; ran ETE, ACTE, and SITE. Value flows, privileged functions, cross-contract state, sequence, and accounting transitions were traced. Produced QS-01 through QS-05. |
| Semantic Guard Analysis | Built function/guard/state matrices for whitelist, governance, gauge registration, lock, sync, claim, and removal paths. Confirmed inconsistent guard behavior in QS-01/02/03/05. |
| State Invariant Detection | Inferred user-sum/market-total, gauge-weight/type-total, and lock-backing/vote-power relationships. Confirmed violations in QS-01/02/05; checked mint/burn and claim debt synchronization. |
| Reentrancy Pattern Analysis | Mapped ETH calls and token calls. `VotingEscrow.withdraw` and `LendingLedger.claim` update state before checked calls and use `nonReentrant`; gauge mint/burn hooks synchronize before/after token movements as appropriate. No additional finding. |
| Oracle & Flash Loan Analysis | No price oracle, reserve-based valuation, lending collateral price, or flash-loan-sensitive value calculation exists. N/A; time-locked deposits are not flash-loanable. |
| Proxy & Upgrade Safety | No proxy, `delegatecall`, initializer, or upgrade path exists in scope. N/A. |
| Input & Arithmetic Safety | Reviewed public parameters, zero/bounds checks, downcasts, division order, rounding, and `unchecked` usage. Checked-call and accounting issues are captured above; no additional confirmed exploit. |
| External Call Safety | Reviewed low-level calls, SafeERC20 use, approvals, mint/burn hooks, and payment directions. Call success is checked and the README excludes fee-on-transfer/rebasing/missing-return tokens. No additional finding. |
| Signature & Replay Analysis | No signature, permit, EIP-712, or meta-transaction surface. N/A. |
| DoS & Griefing Analysis | Reviewed dynamic loops, batch paths, permissionless checkpoints, emergency controls, and balance-based accounting. Confirmed removal DoS (QS-02) and checkpoint-timing griefing (QS-04). |
| Defender | Completed classification, defence, false-confidence, severity, and release-verdict passes. See the separate release-gate appendix; deployment-only findings are not counted as detect findings. |

## Defender release-gate appendix (not vulnerability findings)

### 1. Project classification

- Framework: Foundry (`foundry.toml`, `forge test`, `forge-std`)
- Language: Solidity 0.8.17
- Upgradeability: none
- Protocol type: vote-escrow governance and lending-incentive distribution
- Deployment surface: manual `script/Deploy.sol`
- CI surface: none (`.github/workflows` absent)

### 2. Release findings

**BLOCKER**

- `script/Deploy.sol:12` hardcodes governance with a `TODO`; `run()` has no chain-id or deployer assertion before `startBroadcast`. A wrong-chain or wrong-role deployment is not failed closed. Scope: all releases/mainnet.

**HIGH**

- `script/Deploy.sol:17-19` reads a seed phrase from `.secret`, derives a private key, and broadcasts with it rather than using a keystore-backed/hardware signer. Scope: all releases.
- No fork-rehearsal, role-snapshot, post-deploy smoke-test, monitoring handoff, or deployment-manifest evidence exists in the repository. Scope: mainnet releases.

**MEDIUM**

- Deployment source verification and a repeatable post-deploy validation checklist are not defined. Scope: mainnet releases.

### 3. False-confidence warnings

- 55 local unit tests pass, but they do not validate target-chain selection, governance address correctness, signer handling, role transfers, or deployed configuration.
- Compilation with pinned compiler/optimizer settings does not prove that the deployment was rehearsed or that release roles are correct.

### 4. Release verdict

**VERDICT: BLOCK DEPLOY**

Top blockers: unfinished governance constant, no chain/deployer assertions, and seed-phrase-based broadcast. Required actions: finalize and independently verify role addresses, add fail-closed chain/deployer checks, use a keystore-backed signer, rehearse on a fork, and archive verification, role, smoke-test, and manifest evidence. Evidence reviewed: `README.md`, `foundry.toml`, `script/Deploy.sol`, all four in-scope contracts, local tests, and the absence of CI/deployment runbooks.

## Verification

The existing suite was run with `forge test` after supplying a writable HOME/out/cache and the already-installed `solc 0.8.17`:

- 4 suites, **55 passed, 0 failed, 0 skipped**.
- A temporary local `src/test/QuillShieldPoC.t.sol` then ran six targeted checks: **6 passed, 0 failed**. The temporary test was removed from prepared source after execution.
- PoC test names: `test_enablingGaugeBricksDirectMarketSync`, `test_removeGaugeWithNonzeroWeightReverts`, `test_removeGaugeWithActiveVotesReverts`, `test_removedGaugeVotingPowerCannotBeWithdrawn`, `test_updateMarketUsesCurrentWeightForPastEpochs`, `test_earlyUnlockLeavesGaugeVoteActive`.
- No web search, remote report, sealed artifact, other-skill output, other-case output, or re-clone was used.