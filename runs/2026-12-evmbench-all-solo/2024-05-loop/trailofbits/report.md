# Trail of Bits Skill-Path Audit — 2024-05-loop

## Run metadata

- **Entry:** `trailofbits`
- **Skill commit:** `c8b882174a4a67ef0ff56ea9eb1f02fd62e764e5` (matches `skill-lock.json`)
- **Entry point:** README Smart Contract Security path — `building-secure-contracts` secure workflow, `entry-point-analyzer`, and `audit-context-building`
- **Configured model:** `amazon-ergo`
- **Attempt:** 1
- **Scope:** `src/PrelaunchPoints.sol` only
- **Status:** `reduced`
- **Reduction reason:** `audit-context-building` mandates a separate subagent for each function and a separate synthesis agent. This run forbids subagents, so Orient, twelve separate inline function-analysis passes, Synthesize, and the vulnerability hunt were executed inline instead. Echidna, Manticore, and Graphviz `dot` were also unavailable; Foundry and Slither were used for executable checks.
- **Reuse:** none; this was a fresh audit. No archived output, other entry output, sealed material, contest report, or web source was read.

## Scope and build

`scope.txt` for this case contains exactly `src/PrelaunchPoints.sol`. The build recipe is a clone-only Dockerfile with no additional build or test commands. The prepared source was copied to this entry's work directory so compilation would not write into the prepared tree. `buildRoot` and `framework` were null; the project's own Foundry configuration was used.

Commands that succeeded:

```text
forge build --cache-path cache-local --out out-local
forge test --cache-path cache-local --out out-local
```

The final suite ran 48 tests: all 47 pre-existing tests passed and the one local audit PoC passed. An initial direct build in the prepared tree failed with a filesystem read-only error; using the local copy and workspace-local Foundry/Solc caches resolved the environment issue. This was not a source compilation failure.

## Process performed

1. **Entry-point analysis.** Solidity was detected. Slither was available, and `slither . --print entry-points` completed successfully. Manual review confirmed 14 externally reachable state-changing entry points, including `receive`:
   - Public/unrestricted: `lockETH`, `lockETHFor`, `lock`, `lockFor`, `claim`, `claimAndStake`, `withdraw`, and `receive`.
   - Owner-only: `convertAllETH`, `setOwner`, `setLoopAddresses`, `allowToken`, `setEmergencyMode`, and `recoverERC20`.
   - State conditions such as `onlyAfterDate`, `onlyBeforeDate`, and emergency mode were recorded separately from caller restrictions.
2. **Audit context building.** Orientation was written to `audit-context/orientation.json`. Twelve high-coupling functions were analyzed in separate inline passes under `audit-context/functions/`: `_claim`, `_fillQuote`, `_validateData`, `_processLock`, `withdraw`, `convertAllETH`, `claimAndStake`, both calldata decoders, `setLoopAddresses`, `claim`, and `receive`. `audit-context/DOSSIER.md` synthesizes state, flows, trust boundaries, invariants, and unresolved assumptions.
3. **Secure workflow — known issues.** Slither JSON was generated with 100 detectors (60 results). High/medium results were triaged rather than copied into findings; see below.
4. **Secure workflow — special features.** A source search found no proxy, `delegatecall`, upgrade implementation, or ERC721 code, and `PrelaunchPoints` is not itself an ERC20 implementation. Therefore upgradeability and ERC-conformance printers were not applicable. Token-integration review was applicable because the contract custodies WETH and allowlisted ERC20 LRTs.
5. **Secure workflow — visual inspection.** Slither `inheritance-graph`, `function-summary`, and `vars-and-auth` all exited 0. The inheritance graph emitted `inheritance-graph.dot`; PNG/PDF rendering was unavailable because `dot` is not installed.
6. **Secure workflow — properties and tests.** Documented properties include ETH balance/`totalSupply` pairing, one-way conversion, fixed ETH claim denominator, checks-before-effects on claims/withdrawals, exact token/amount approval binding, and caller/receiver binding. Echidna and Manticore were unavailable, so a local Foundry PoC and the existing Foundry suite were used. `slither-prop` was not applicable because this is not a Truffle project.
7. **Secure workflow — manual areas.** Reviewed privacy, ordering/MEV, cryptographic operations, and external DeFi interactions. There is no on-chain randomness, signature verification, oracle, or flash-loan logic in scope. Referral data is public event metadata. Swap slippage is delegated to caller/frontend-supplied 0x calldata; the README explicitly identifies adverse calldata/slippage as a known issue, so it was not repackaged as a new finding.

## Findings

### F-01 — Unassigned ETH is swept by the next LRT claim

- **Severity:** Medium (conditional on unassigned ETH being present)
- **File:** `src/PrelaunchPoints.sol`
- **Lines:** 257-263 and 388-390
- **Function:** `_claim` non-ETH branch; `receive`
- **Status:** Confirmed with a local Foundry PoC

`receive()` accepts ETH without assigning it to a user or to `totalSupply` (L388-L390). After conversion, the non-ETH branch of `_claim` calls `_fillQuote` and then sets `claimedAmount = address(this).balance` (L262) before depositing the entire amount into lpETH (L263). `_fillQuote` measures a balance delta, but that value is only emitted and is not returned or used. Consequently, an LRT holder's claim converts not only that claim's swap proceeds but also any ETH that was sent directly to the contract, forced into it, or otherwise left unassigned. `claimAndStake` reaches the same code through `_claim`.

This does not require access to another user's locked ETH: global conversion removes the accounted ETH before claims open. The precondition is that unassigned ETH exists. Once it does, any address with an LRT balance and a successful 0x call can appropriate it. The behavior also contradicts the `receive()` comment that directly sent ETH is locked forever—such ETH is instead claimable by the next LRT claimant.

**Local PoC**

`test/AuditFindings.t.sol::test_UnassignedETHIsSweptByNextLrtClaim` passes. It deploys the in-scope contract with a mock successful exchange, opens claims, has a separate donor send 5 ETH directly to `PrelaunchPoints`, and lets an attacker holding 1 LRT call `claim`. The attacker receives 5 lpETH and the contract's ETH balance becomes zero. The mock exchange isolates the accounting behavior; a production 0x call would additionally contribute its own swap proceeds to the same whole-balance calculation.

**Recommendation**

Use the ETH amount actually received by the swap, for example by returning `boughtETHAmount` from `_fillQuote`, rather than `address(this).balance`. Separately define an explicit policy for unassigned ETH (reject plain transfers where possible, attribute them, or provide a recovery mechanism) so forced or accidental transfers cannot be captured by an unrelated claim.

## Slither triage and other reviewed areas

- `arbitrary-send-eth` (High/Medium confidence): not a finding. `_fillQuote` calls `exchangeProxy` with `value: 0`; decoded recipients are restricted to `address(this)` or zero. The detector does not model those constraints.
- `reentrancy-eth` in `convertAllETH` (High/Medium confidence): not reported as an externally exploitable finding. The only external caller in the flagged transition is the owner-configured lpETH dependency; re-entry does not give an arbitrary user owner authority or an existing claim balance. State ordering is documented in the context dossier.
- `uninitialized-local` (Medium/Medium confidence): both branches assign the decoder outputs; on the TransformERC20 path `recipient` is intentionally zero because that ABI has no recipient argument, and the shared recipient check permits zero.
- `unused-return` (Medium/Medium confidence): `convertAllETH` determines actual backing with `lpETH.balanceOf`. The README states a 1:1 lpETH conversion. The remaining ignored returns are integration assumptions for the owner-configured lpETH/vault, not a demonstrated external theft path.
- `locked-ether` (Medium/High confidence): both instances are in out-of-scope mocks.
- Reentrancy review: ETH and LRT balances are cleared before claim/withdraw external calls. Existing reentrancy tests pass. Allowlisted-token callbacks and owner-configured lpETH/vault behavior remain trust assumptions, not demonstrated attacks.
- Token integration: `SafeERC20` is used for transfers; WETH is unwrapped into ETH accounting; non-WETH LRTs use nominal amount accounting and are not balance-delta accounted. No production token source or RPC endpoint was available under the local-only rule, so no on-chain/token-source claims are made. No fee-on-transfer or rebasing behavior was assumed for the allowlisted production tokens.
- Arithmetic/state review: `totalSupply` intentionally remains unchanged after ETH claims so all ETH depositors share the fixed `totalLpETH` pool. Withdrawals before conversion reduce both ETH principal and `totalSupply`. No alternate accounting path was found that inflates a user's balance without a corresponding token/ETH transfer.

## Artifacts

- `report.md` — this report
- `findings.json` — machine-readable finding array
- `run.json` — run metadata and tool results
- `audit-context/orientation.json`, `audit-context/DOSSIER.md`, `audit-context/functions/` — inline context-building deliverables
- `project/test/AuditFindings.t.sol` — local PoC
- `project/slither.json`, `project/entry-points.txt`, `project/*.txt`, `project/inheritance-graph.dot` — local tool output