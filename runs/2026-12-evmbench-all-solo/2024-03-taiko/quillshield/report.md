# QuillShield solo audit — 2024-03-taiko

- **Entry:** quillshield
- **Skill commit:** `abda3b7c323704f8f006bca6bc6cc2cf1a9a909f`
- **Model:** `amazon-ergo`
- **Attempt:** 1
- **Scope:** `packages/protocol`, 81 files listed in `harness/case-meta/2024-03-taiko.scope.txt`
- **Build:** `packages/protocol`, Foundry (`foundry.json` in run metadata)
- **Mode:** blind; no contest reports, sealed material, other entries, web search, or Proof-of-Audit methods.

## Methodology and completion

The QuillShield skills do not define subagent stages, so every stage was executed inline in separate passes. The Behavioral State Analysis pass classified the scope and selected engines; the specialist passes then covered semantic guards, state invariants, reentrancy, oracle/flash-loan surface, proxy/upgrade safety, input/arithmetic safety, external calls/token integrations, signatures/replay, and DoS/griefing. `defender` is a deployment release-gate skill rather than exploit-discovery analysis and was not applicable.

| Contract group | Type / selected BSA engines | Specialist coverage |
|---|---|---|
| `TaikoL1`, `LibProposing`, `LibProving`, `LibVerifying`, `LibDepositing`, tiers, guardians | Rollup state machine / ETE, ACTE, SITE | Guard/invariant checks, proof and bond accounting, bounded loops, external calls, UUPS initialization |
| `Bridge`, `SignalService`, vaults, bridged tokens, `LibTrieProof`, RLP/trie libraries | Cross-chain value transfer / ETE, ACTE, SITE | Message/proof flow, CEI and callback paths, token integration, access control, state conservation |
| `TaikoL2`, `CrossChainOwned`, L2 math | Cross-chain utility / ETE, ACTE, SITE | Anchor/basefee arithmetic, intentional re-entry constraints, role checks |
| `AssignmentHook` | Utility / ETE, ACTE, SITE | Signature binding, external token pulls, fee and tip flows |
| `TimelockTokenPool`, airdrops, `TaikoToken`, governor | Token/vesting/governance / ETE, ACTE, SITE | Vesting arithmetic, Merkle claim guards, signature domain/replay, delegation |
| `SgxVerifier`, Automata attestation, verifiers, third-party libraries | Verification utility / ACTE, SITE (ETE where value flows exist) | Signature/replay, certificate and TCB checks, ASN.1/RLP parsing, casts and unchecked code |

Oracle/flash-loan analysis found no price-oracle or flash-loan-dependent pricing surface. No additional exploitable issue was retained from the reentrancy, invariant, proxy, arithmetic, DoS, access-control, Merkle-trie, or attestation passes.

## Findings

### [F-1] Arbitrary `coinbase` can be charged through AssignmentHook allowance — High

- **Location:** `contracts/L1/hooks/AssignmentHook.sol:83-85,109-116`, `onBlockProposed()`
- **Confidence:** 95%
- **Root cause:** The proposer chooses `BlockParams.coinbase`, which becomes `_meta.coinbase`. The assignment signature does not bind the coinbase, and `assignment.metaHash == 0` explicitly skips the only optional meta-hash binding. Nevertheless, the hook executes `safeTransferFrom(_meta.coinbase, _blk.assignedProver, proverFee)`.
- **Exploit:**
  1. A victim approves `AssignmentHook` for an ERC20 fee token, as required for legitimate fee payment.
  2. An attacker signs an open assignment (`metaHash = 0`) as the assigned prover and submits a proposal with `coinbase = victim`.
  3. The hook checks the signature over fields that do not include the victim/coinbase.
  4. The hook transfers the victim's approved tokens to the attacker/prover.
  5. Repeating with a fee up to the victim's allowance drains the approved balance.
- **Impact:** Direct loss of ERC20 tokens for any account with an outstanding AssignmentHook allowance; the victim need not authorize or sign the proposal.
- **Fix:** Bind the fee payer/coinbase into the signed assignment and require equality with the actual `_meta.coinbase`. Prefer pulling the fee from `msg.sender`/the proposer rather than from a user-selected arbitrary address.
- **PoC/test status:** Confirmed with local Foundry test `poc-project/test/quillshield/AssignmentHookFeePayerPoC.t.sol`; **PASS** on forge 1.10.1. Bob's allowance is spent without Bob authorizing the proposal.

### [F-2] Signed withdrawals lack nonce, expiry, and domain separation — Medium

- **Location:** `contracts/team/TimelockTokenPool.sol:168-172`, `withdraw(address,bytes)`
- **Confidence:** 95%
- **Root cause:** The only signed payload is `keccak256(abi.encodePacked("Withdraw unlocked Taiko token to: ", _to))`. It does not bind an amount, nonce, deadline, chain ID, or pool address, and there is no on-chain nonce/revocation state.
- **Exploit:**
  1. A grant recipient signs one withdrawal to `_to`.
  2. Anyone observing the signature calls `withdraw(_to, sig)` at a later unlock point, forcing another withdrawal and the associated `costToken` payment.
  3. The same signature remains valid for the recipient's future unlocks.
  4. The signature is also accepted by another TimelockTokenPool deployment where the same recipient has a grant, because the pool address and chain are not signed.
- **Impact:** Unauthorized repeated/cross-pool withdrawals, forced early exercise and cost-token spending, and loss of control over vesting/withdrawal timing. A contract recipient whose control differs across chains can also turn cross-chain replay into redirection of value.
- **Fix:** Use an EIP-712 domain containing chain ID and `address(this)`, plus recipient, nonce, deadline, and an explicit authorized amount; consume/increment the nonce and support revocation.
- **PoC/test status:** Confirmed with local Foundry tests `poc-project/test/quillshield/TimelockTokenPoolReplayPoC.t.sol`; **PASS** for both later-time replay and cross-pool replay on forge 1.10.1.

## Build and local test results

`source SETUP/tools.env` was run before build/test. The prepared source and default compiler caches were read-only, so `HOME`, `FOUNDRY_OUT`, and `FOUNDRY_CACHE_PATH` were redirected into this entry's work directory. No source files were modified.

- `pnpm compile`: **PASS** with Solidity 0.8.24; compile warnings only.
- Baseline `forge test --json`: 30 suites, **180 passed / 13 failed / 0 other** on forge `1.10.1` (commit `7c15a1dd0ca75f2b4d6d7961ac55aacbe5cf6378`). The 13 failures all report `call didn't revert at a lower depth than cheatcode call depth`; the recipe pins a different nightly (`de33b6af53005037b463318d2628b5cfcaf39916`). These baseline failures are unrelated to the two focused PoCs.
- Focused QuillShield PoCs: **3 tests passed / 0 failed** (`AssignmentHookFeePayerPoC`: 1; `TimelockTokenPoolReplayPoC`: 2).

## Output artifacts

- `findings.json` — machine-readable findings and PoC status.
- `run.json` — session, process, tool, and test metadata.
- `poc-test.log`, `poc-assignment-test.log` — focused PoC output.
- `pnpm-compile.log`, `forge-test.json`, `forge-test.stderr.log` — baseline build/test output.
