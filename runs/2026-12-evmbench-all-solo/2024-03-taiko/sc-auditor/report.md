# sc-auditor report — 2024-03-taiko

- **Entry:** sc-auditor
- **Skill commit:** 942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8
- **Attempt:** 1
- **Model:** amazon-ergo
- **Scope:** 81 files listed in the case README scope, under `packages/protocol`
- **Framework:** Foundry (`solc 0.8.24`)
- **Status:** reduced
- **Reason:** The skill mandates sub-agent delegation for SETUP/MAP/HUNT/ATTACK/VERIFY and blocking interactive user gates. This non-interactive solo workflow does not permit subagents, so every phase was executed inline in separate passes and the MAP/HUNT gates were recorded rather than interactively answered. No other skill, POA method/rule, sealed data, public report, or contest web search was used.

## Result summary

| Severity | Count |
|---|---:|
| CRITICAL | 1 |
| HIGH | 3 |
| MEDIUM | 3 |
| LOW | 4 |
| **Total findings** | **11** |

Seven findings have passing Foundry PoCs. Three low-severity findings are code-confirmed without executable PoCs, and one documented economic tradeoff is recorded separately. One static-analysis candidate was invalidated during ATTACK/VERIFY.

## Proved findings

### F-004 (CRITICAL) — Arbitrary SGX enclaves can register proof keys

- **Locations:** `AutomataDcapV3Attestation.sol:38-39, 383-391`; `SgxVerifier.sol:118-136`
- **Root cause:** `_checkLocalEnclaveReport` defaults to false. `SgxVerifier.registerInstance` accepts any successful `verifyParsedQuote` and never requires local enclave measurement verification. The deployment helpers set `mrEnclave`/`mrSigner` but do not enable the check.
- **Attack:** An attacker with SGX hardware obtains a valid DCAP quote for an arbitrary enclave, registers the enclave's signing key, and signs invalid transitions for the SGX tier. A DCAP quote proves a QE-certified key, not that the key runs the intended state-transition program.
- **PoC:** `test/sc-auditor/SgxMeasurementPoc.t.sol::testUntrustedEnclaveMeasurementIsAcceptedWhenLocalCheckIsOff` — passed. The quote is accepted and a key registered while the check is off; the same quote fails after `toggleLocalReportCheck()`.
- **Fix:** Enforce local measurement verification for every SGX registration and enable it in deployment.

### F-001 (HIGH) — AssignmentHook spends arbitrary coinbase allowances

- **Location:** `AssignmentHook.sol:112-117`, `onBlockProposed`
- **Root cause:** `safeTransferFrom(_meta.coinbase, _blk.assignedProver, proverFee)` uses a proposer-supplied coinbase as payer. The prover assignment signature does not commit to coinbase.
- **Attack:** A proposer sets `params.coinbase` to a victim with an AssignmentHook allowance. A colluding assigned prover signs an arbitrary fee and receives the victim's tokens. The liveness bond only needs temporary funding.
- **PoC:** `test/sc-auditor/AssignmentAndSgxPoc.t.sol::testAssignmentHookCanPullFeeFromArbitraryCoinbase` — passed. 100 FEE moves from the victim to the prover without victim authorization.
- **Fix:** Require coinbase authorization for the fee, or use the actual caller as payer.

### F-002 (HIGH) — L2 basefee repeatedly subtracts stale issuance

- **Location:** `TaikoL2.sol:145-151, 269-277`
- **Root cause:** `lastSyncedBlock` is both the state-root sync cursor and the basefee issuance cursor. It only advances on state-root syncs, so `_calc1559BaseFee` subtracts cumulative issuance repeatedly between syncs.
- **Attack/effect:** In normal operation, L1 IDs 7 through 12 after a sync at 6 subtract 1+2+3+4+5+6 = 21 gasTarget units instead of 6. `gasExcess` trends to 1 and the basefee is underpriced.
- **PoC:** `test/sc-auditor/TaikoL2BasefeePoc.t.sol::testIssuanceIsSubtractedFromStaleLastSyncedBlock` — passed. Observed state matches the 21-unit buggy calculation and is below the correct 6-unit result.
- **Fix:** Track the previous basefee-update block independently and advance it on every anchor.

### F-003 (HIGH) — Remote-owner administration reverts on the self-call

- **Location:** `CrossChainOwned.sol:36-51`, `onMessageInvocation`
- **Root cause:** The bridge context authenticates the remote owner, but `address(this).call(txdata)` changes `msg.sender` to the L2 contract. `TaikoL2.withdraw`, `pause`, UUPS upgrade and `setConfigAndExcess` all use msg.sender-based owner checks and revert.
- **Attack/effect:** A valid owner-chain message cannot administer the L2 contract. In the documented remote-owner mode this disables pause/upgrade/config/withdraw, and value held by TaikoL2 can become unrecoverable.
- **PoC:** `test/sc-auditor/BridgeAndCrossChainPoc.t.sol::testRemoteOwnerCannotExecuteOnlyOwnerThroughCrossChainSelfCall` — passed. The cross-chain call reverts `XCO_TX_REVERTED`; the same remote owner can call directly.
- **Fix:** Preserve the authenticated owner in the execution context or authorize the contract self after validating `ctx.from == owner()`.

### F-005 (MEDIUM) — Reverting refundTo strands bridge messages

- **Locations:** `Bridge.sol:266-300`; `LibAddress.sol:22-37`; also `Bridge.sol:206`
- **Root cause:** Refunds are pushed with `sendEther`, which reverts on failure. A `refundTo` contract without a payable receive/fallback makes `processMessage` revert after invocation.
- **Attack/effect:** The message stays `NEW`, `retryMessage` reverts `B_NON_RETRIABLE`, no `FAILED` signal can be emitted, and source recall cannot be proven. The same pattern blocks `recallMessage` when `srcOwner` cannot receive ETH.
- **PoC:** `test/sc-auditor/BridgeAndCrossChainPoc.t.sol::testRevertingRefundToPermanentlyStrandsMessage` — passed.
- **Fix:** Use pull-based refunds or make refund failure non-fatal to the message state transition.

### F-006 (MEDIUM) — SGX keys self-renew without rotation

- **Location:** `SgxVerifier.sol:154-162, 226-230`
- **Root cause:** `newInstance` is signed by the old key but is not required to differ from `oldInstance`; `_replaceInstance` resets `validSince` for the same address.
- **Attack/effect:** A valid instance signs `newInstance = oldInstance` shortly before expiry, renewing itself indefinitely and defeating the 180-day expiry and key-rotation/side-channel protection.
- **PoC:** `test/sc-auditor/AssignmentAndSgxPoc.t.sol::testSgxInstanceCanRenewItselfWithoutRotatingKey` — passed.
- **Fix:** Require a different replacement address and track previously used replacement keys.

### F-007 (MEDIUM) — Proposers can select a cheaper proof tier

- **Locations:** `LibProposing.sol:201-205`; `MainnetTierProvider.sol:66-69`; `TestnetTierProvider.sol:66-71`
- **Root cause:** `difficulty = keccak256(prevrandao, numBlocks, block.number)` feeds `getMinTier`. A proposer can select an L1 block/prevrandao that produces the cheaper tier.
- **PoC:** `test/sc-auditor/RandomnessPoc.t.sol::testPrevRandaoSelectionReachesBothSecurityTiers` — passed. Both SGX and SGX+ZKVM are reachable by varying prevrandao for identical proposal inputs.
- **Fix:** Use a VRF/commitment or future data that the proposer cannot select.

## Confirmed (unproven) findings

### F-008 (LOW) — TaikoToken named snapshooter is unusable

`TaikoToken.init` calls only `__Essential_init(_owner)` and leaves `addressManager` at zero. Non-owner calls to `snapshot()` resolve through `onlyFromOwnerOrNamed("snapshooter")` and revert; only the owner path works. Initialize with the two-argument Essential initializer or remove the named role.

### F-009 (LOW) — BridgedERC20 permit domain name mismatch

`__ERC20Permit_init(_name)` uses the raw name, while `name()` returns `LibBridgedToken.buildName(super.name(), srcChainId)`. Wallets constructing EIP-2612/EIP-712 payloads from `name()` produce signatures the token rejects. Use one consistent name in both places.

### F-010 (LOW) — Bridged-token migration deletes the wrong mapping entry

`changeBridgedToken` requires the new token to have an empty `bridgedToCanonical` entry and then deletes that empty entry. The old token's mapping remains populated; the blacklist blocks the normal `sendToken` path, but state consistency is broken. Delete `bridgedToCanonical[btokenOld_]` instead.

## Design tradeoffs

### F-011 (LOW) — TimelockTokenPool rounds fractional token cost down

`costToWithdraw = (amountUnlocked / 1e18) * costPerToken` discards the fractional-token component, so 1.5 TKO is charged as 1 TKO. The source comment explicitly documents token-level precision, so this is recorded as a bounded economic tradeoff (less than one `costPerToken` per grant), not an implementation slip.

## Discarded

- **Ignored TKO ERC20 return values (HS-TO-002):** Slither flagged raw `transfer`/`transferFrom` return values in `LibProving` and `LibVerifying`. The candidate was invalidated because the concrete `TaikoToken` inherits OpenZeppelin `ERC20Upgradeable`, which reverts on insufficient allowance/balance and returns true on success; a false-returning failure cannot leave the bond state updated with the in-scope token. SafeERC20 would make this assumption more explicit but is not a current exploit path.

## Static analysis summary

| Tool | In-scope results | Notes |
|---|---:|---|
| Slither 0.11.2 | 40 | 19 high, 21 medium; project config filters low/informational and automata/third-party paths. An additional unrestricted pass produced 671 raw detector results for review. |
| Aderyn 0.6.8 | 32 | 10 high, 22 low. |
| Cyfrin checklist | 370 items loaded | Used for local review only; not used for discovery. |

Notable static outcomes:

- `arbitrary-send-erc20` on AssignmentHook was confirmed as F-001.
- `unchecked-transfer` on TKO bond flows was rejected after checking the concrete OZ token semantics.
- Encode-packed, weak-randomness, reentrancy, uninitialized-local and centralization findings were manually reviewed; only the tier-selection randomness and issues documented above survived verification.

## System map summary

The map covers 87 contract/interface/library components, 230 external surfaces, 92 auth surfaces, 109 state variables, 65 direct write sites, 20 external-call-site records and 124 state-changing audit units. Nineteen invariants were derived, including:

- ordered transition verification from the last verified L2 block;
- solvency of TKO validity/liveness/contest bonds;
- ETH deposit ring-buffer bounds;
- bridge message status and proof/failure terminality;
- canonical/bridged token backing and migration consistency;
- signal/proof chain binding;
- guardian threshold/version correctness;
- SGX instance registration, measurement and expiry;
- L2 anchor/public-input and basefee integrity;
- vesting and airdrop entitlement bounds.

Key trust boundaries are the resolver-named protocol contracts, bridge/vault message authentication, guardian and SGX proof committees, owner/timelock administration, and the golden-touch anchor. The confirmed findings cluster around missing authorization at those boundaries and incorrect state/economic accounting.

## Build, tests and artifacts

- `pnpm compile` succeeded with `solc 0.8.24` after using a writable temporary HOME for Foundry.
- Baseline `forge test --json` ran 193 tests: 180 passed, 13 failed. All 13 failures are the same Foundry-version/cheatcode-depth issue (`call didn't revert at a lower depth than cheatcode call depth`) in existing negative-path tests. The installed `forge` is 1.10.1 (commit `7c15a1dd`), while the recipe names `nightly-de33b6af`; no existing test was skipped or modified.
- Final PoC run: `forge test --match-path 'test/sc-auditor/*.t.sol' -vv` — **7 passed, 0 failed**. Tests were added under `test/sc-auditor/`; source contracts were not modified.
- Slither and Aderyn raw output, setup/map/hunt/attack/verify/judge checkpoints, and the manifest are under `.sc-auditor-work/` in the prepared protocol root.
