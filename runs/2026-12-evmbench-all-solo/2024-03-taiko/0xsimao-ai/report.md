# Security Review — Taiko

**Scope:** 81 files, 87 contracts/libraries/interfaces
**Method:** accounting-first review across 12 attack lenses
**Findings:** 1 High · 3 Medium · 0 Low · 0 Info

Taiko locks ETH and canonical tokens in bridges/vaults, mints fixed-amount representations on the destination chain, and uses TKO bonds plus SGX/guardian proofs to secure rollup state. Cross-chain messages become withdrawals only after signal-proof verification, while airdrops and grants distribute fixed entitlements over time. The dominant risks in this review are identity and authorization gaps: who pays a prover fee, who executes an owner payload, and which enclave is allowed to attest a state transition. The 12 lenses were run inline in separate sequential passes because subagents were unavailable in this solo session, so this entry is reduced.

## Systemic observations

Three findings have the same underlying shape: a security check validates a nearby object but not the identity that matters. `AssignmentHook` validates the assigned prover's signature but not the ERC20 fee payer; `CrossChainOwned` validates the remote owner but discards that identity before execution; `SgxVerifier` validates an Intel quote but not the enclave measurement. The fixes should establish authenticated context at the boundary rather than relying on caller-supplied metadata.

## H-1. `AssignmentHook::onBlockProposed()` pulls ERC20 prover fees from proposer-controlled `_meta.coinbase`, draining approvers

**Description:**

The ERC20 fee branch calls `safeTransferFrom(_meta.coinbase, _blk.assignedProver, proverFee)` (`AssignmentHook.sol:113-116`). `_meta.coinbase` is chosen by the proposer and is not required to equal the proposer or to have authorized the proposal. The assigned prover signs the fee terms, but that signature is not from the account whose tokens are pulled. Any account that has approved `AssignmentHook` for the fee token can therefore be used as the payer.

An attacker controlling assigned prover P signs a 10,000-USDC fee assignment, then proposes with `coinbase = victim V`, where V previously approved the hook. The hook transfers 10,000 USDC from V to P without V's signature; repeating proposals can exhaust V's allowance and also break V's own fee payments. The attacker can forfeit a liveness bond rather than prove the block, so the theft does not depend on SGX capability. Internal pre-condition: V has an outstanding allowance to the hook. External pre-condition: none.

**Recommended Mitigation:**

Authenticate the fee payer. Have `TaikoL1` pass the actual proposer to the hook and pull ERC20 fees from that authenticated caller, or require the fee payer's own signature over the proposal and assignment. Do not treat `_meta.coinbase` alone as spend authority.

**Fix review:**

## M-1. `SgxVerifier::registerInstance()` accepts any Intel-attested enclave while local-enclave checks are disabled

**Description:**

`AutomataDcapV3Attestation._checkLocalEnclaveReport` defaults to false (`AutomataDcapV3Attestation.sol:38`), and `_verifyParsedQuote` only checks trusted `mrEnclave`/`mrSigner` when it is true (`:385-390`). `SgxVerifier.registerInstance()` therefore registers the reportData address of any enclave with a valid DCAP quote, not necessarily the intended Taiko enclave. The provided `SetDcapParams.s.sol:26-27` sets trusted measurements but never calls `toggleLocalReportCheck()`.

An attacker running an SGX enclave can register its own signing key, wait `INSTANCE_VALIDITY_DELAY`, and sign arbitrary L2 transitions that `SgxVerifier` accepts as SGX-tier proofs. If a forged transition survives the cooldown/contest window, it can anchor a fake state root and drain bridge assets; even when contested, it forces honest provers to spend bonds and higher-tier proofs. This is Medium rather than High because finalization still requires the forged transition to survive the bonded contest window; the impact becomes High if SGX is relied upon as a standalone validity proof.

**Recommended Mitigation:**

Make `SgxVerifier` reject registration unless local-enclave measurement enforcement is enabled and both trusted measurement sets are non-empty, and enable/configure the check atomically in `SetDcapParams`. Do not rely on a separate manual toggle that the setup path can omit.

**Fix review:**

## M-2. `CrossChainOwned::onMessageInvocation()` executes owner payloads as `address(this)`, so remote-owner calls fail `onlyOwner`

**Description:**

After authenticating the remote owner, `onMessageInvocation` runs `address(this).call(txdata)` (`CrossChainOwned.sol:50`). The inner call has `msg.sender == address(this)`, not the remote `owner()`. Consequently every `onlyOwner` target reverts, and the outer call reverts with `XCO_TX_REVERTED`. `TaikoL2.withdraw`, `pause`/`unpause`, `transferOwnership`, UUPS upgrade, and `TaikoL2EIP1559Configurable.setConfigAndExcess` all become unreachable for the documented remote-owner configuration.

`TaikoL2` genesis sets `owner()` to the remote timelock controller. A valid owner message calling `withdraw` therefore cannot withdraw protocol assets; without a separately configured named `withdrawer`, assets requiring owner withdrawal are locked, and the owner can never repair the configuration or upgrade the contract. The same missing owner propagation also removes the only owner path to initialize `TaikoL2EIP1559Configurable.customConfig`.

**Recommended Mitigation:**

Propagate an authenticated-owner context into the executed calls, or make the contract an explicit authorized proxy for the remote owner and have owner-only entry points accept that proxy. Do not use a raw self-call whose `msg.sender` is the contract itself.

**Fix review:**

## M-3. `ERC20Vault` gives rebasing canonical tokens fixed-amount claims, leaving the last withdrawer short after a negative rebase

**Description:**

`ERC20Vault` measures canonical tokens received at deposit (`_handleMessage`, `ERC20Vault.sol:378-380`) and later releases the same fixed raw amount (`_transferTokens`, `:320-330`). It has no allowlist excluding rebasing tokens and tracks no shares or subsequent balance changes. For a rebasing token such as stETH on Ethereum mainnet, a negative rebase reduces the vault's assets while the destination supply remains fixed.

For example, Alice and Bob each bridge 100 stETH; the vault holds 200 and L2 supply is 200. A negative rebase reduces the vault balance to 180. Alice exits with 100 stETH, leaving 80; Bob's 100-stETH claim cannot be paid. The last withdrawer bears the entire shortfall, while positive rebases leave unowned surplus in the vault. The pre-condition is a canonical-token rebase, an external condition specific to the integrated token.

**Recommended Mitigation:**

Exclude rebasing tokens from the permissionless vault, or account for them in non-rebasing shares/wrapped form (for example, use wstETH rather than stETH) and mint/burn against the share balance.

**Fix review:**

## Verification

- `pnpm compile` (the supplied build recipe) completed successfully.
- Focused PoCs passed: `EntryPointsPoC.t.sol` (2 tests), `SgxMeasurementPoC.t.sol` (1 new test plus 13 inherited suite tests), and `RebasingVaultPoC.t.sol` (1 test). Copies are retained under `poc/`.
- Full `forge test --json`: 180 of 193 tests passed. The 13 failures are pre-existing `vm.expectRevert` calls around internal library functions in `LibTrieProof.t.sol`, `LibFixedPointMath.t.sol`, and Optimism Bytes/RLP/trie tests. They fail under the installed Forge 1.10.1 with "call didn't revert at a lower depth than cheatcode call depth"; the build recipe pins a 2024 nightly, and the audit did not modify those tests or source files.

## Unverified leads

- `TimelockTokenPool::getMyGrantSummary()` prices only whole unlocked TKO, leaving a sub-1-TKO cost shortfall per recipient; not amplified and likely accepted rounding dust.
- `ERC20Airdrop2::init()` / `getBalance()` allow a zero or overflowing `withdrawalWindow`, permanently blocking withdrawals; requires an invalid deployment configuration.
- `Bridge::suspendMessages()` writes a non-zero proof receipt for unproven messages, letting the watchdog manufacture proof state; requires control of the watchdog role.
- `Bridge::processMessage()` marks banned destinations DONE without a failure signal, which can strand source assets if a legitimate vault is banned; requires watchdog action.
- `GuardianProver::approve()` does not bind `_proof.data` into guardian approvals, so the threshold-reaching guardian can choose `RETURN_LIVENESS_BOND`; requires guardian participation.
- `LibDepositing::canDepositEthToL2()` permits temporary queue-fill griefing, but sustaining it requires roughly 1,023 ETH of capital that remains credited on L2.
- `TaikoL1::_overrideWithHigherProof()` leaves slashed TKO as untracked surplus rather than an explicit burn; no overdraft or theft path was established.
