# Ultrafuzz audit report: 2024-02-althea-liquid-infrastructure

- Entry: `ultrafuzz`
- Skill commit: `6b6769432399657013d3505be22fda5804ce2937`
- Configured model: `amazon-ergo`
- Attempt: `1`
- Status: **reduced**
- Scope: `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`
- Target framework: Hardhat (Solidity `0.8.12`), with an isolated Foundry test harness for this audit

## Summary

Two holder-accounting defects were confirmed with executable local tests. The first lets an approved holder create duplicate holder entries with zero-value transfers and corrupt reward distribution, potentially locking transfers, mints and burns. The second lets every burn permanently append the zero address to the holder array.

This was an inline Amazon Ergo execution, not a real Ultrafuzz Docker/Modal run. The runner requires Bun >=1.3.0, while Bun 1.2.14 is installed; its lockfile could not be parsed. Docker and Modal were unavailable, and no provider API credentials were present. Independent Ultrafuzz hunter, property-lens, verifier and appeal subagents were therefore not run. See `inline-process.md` for the stages that did and did not run.

## Findings

### UF-001 — High: zero-value transfers duplicate holders and can lock/corrupt distribution

**Location:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol:142-145`, `198-234`
**Function:** `_beforeTokenTransfer(address,address,uint256)` / `distribute(uint256)`

`_beforeTokenTransfer` treats a zero pre-transfer balance as proof that `to` is not already in `holders`:

```solidity
bool exists = (this.balanceOf(to) != 0);
if (!exists) {
    holders.push(to);
}
```

It does not check `amount > 0` or actual set membership. Consequently, repeated zero-value transfers to an approved zero-balance address append that address repeatedly. A later non-zero transfer appends it once more.

Each duplicate entry is paid again by `distribute`, because the loop uses the holder's current INFRA balance for every entry and there is no per-epoch paid marker. Duplicate entries therefore make the sum of entitlements exceed the reward balance. A caller can process the duplicate entries in one chunk, which persists `LockedForDistribution = true` and `nextDistributionRecipient`, and then the next chunk reverts on an insufficient ERC20 balance. The reverting chunk rolls back only its own progress; subsequent calls return to the same state and revert again. Transfers, mints and burns remain locked.

The owner has no function that removes duplicate holder entries. The only demonstrated recovery is to replace `distributableERC20s` with an empty list, allowing the remaining entries to be marked processed without paying them. That abandons the affected payout and leaves the duplicates in place for subsequent epochs.

**Executable PoC:** `fuzz/test/LiquidInfrastructureFuzz.t.sol::test_zeroValueTransfersBrickDistributionAndLockTransfers`

The test uses two ordinary approved holders, Alice and Bob. Alice makes four zero-value transfers to Bob, then transfers her whole balance to him; the holder array is left with five Bob entries and Alice is removed by the swap/pop logic. Bob transfers all but 10 INFRA back to Alice, leaving `[Bob, Bob, Bob, Bob, Bob, Alice]` with Bob first.

With 9,990 INFRA supply and 9,990 reward tokens, entitlement per INFRA token is 1:

1. `distribute(5)` pays Bob five times against his 10-INFRA balance: 50 reward tokens. It leaves 9,940 reward tokens and persists the open distribution.
2. `distribute(1)` tries to pay Alice 9,980 from 9,940 and reverts.
3. A retry also reverts; `LockedForDistribution` remains true and Alice's INFRA transfer is rejected.
4. Bob has received 50 instead of his fair 10, while Alice has received 0 instead of 9,980.
5. If the owner clears the distributable token list, the distribution can be ended, but Alice still receives nothing and the duplicate entries remain.

**Result:** PASS (the test confirms the vulnerable behavior).

### UF-002 — Medium: every burn permanently appends `address(0)` to `holders`

**Location:** `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol:142-145`, `164-176`
**Function:** `_beforeTokenTransfer(address,address,uint256)` / `_afterTokenTransfer(address,address,uint256)`

A burn calls `_beforeTokenTransfer(from, address(0), amount)`. Since `balanceOf(address(0))` is zero, the code appends `address(0)` on every burn. `_afterTokenTransfer` only removes `from`; it never removes `to == address(0)`. Burning one unit repeatedly therefore adds one permanent zero-address entry per call.

The array has no owner cleanup operation. Its unbounded growth increases the cost of transfers (which scan the array in `_afterTokenTransfer`) and distributions (which iterate it), eventually creating a block-gas denial of service. This trigger does not require the zero address to be allowlisted.

**Executable PoC:** `fuzz/test/LiquidInfrastructureFuzz.t.sol::test_eachBurnAppendsTheZeroAddress`

The test records one holder after minting, burns one unit three times, and confirms that the holder array length becomes four with three `address(0)` entries. A stateful invariant campaign independently shrunk to `HolderHandler.burn(0)` (burning one unit) as a one-call violation of `holders are unique and non-zero`.

**Result:** PASS (the test confirms the vulnerable behavior).

## Verification performed

| Check | Result |
| --- | --- |
| Existing project `npm test` | 6 Hardhat tests passed (4s). A first attempt failed only because `/root/.config` is read-only; rerunning with `HOME`, `XDG_CONFIG_HOME` and `TMPDIR` inside the audit directory passed. |
| Deterministic Foundry PoCs (`forge test --match-test 'test_'`) | 2 passed, 0 failed. Both passing tests assert vulnerable behavior. |
| Foundry fuzz campaign, 64 configured runs | Property failed with counterexample `zeroTransfers=2, burns=0`; this confirms duplicate holder creation. Output: `fuzz/fuzz-result.txt`. |
| Stateful invariant campaign, 32 runs / depth 25 configured | Failed on run 2 after 31 calls; shrunk to `HolderHandler.burn(0)`. Output: `fuzz/invariant-result.txt`. |
| Slither 0.11.2 | Completed 100 detectors and reported 60 items. Loop/reentrancy and style items were reviewed; only the two demonstrated issues above are reported as findings. |
| Ultrafuzz Pareto offline Python tests | 42 tests passed in 0.453s. |
| Ultrafuzz runner build | Not possible: Bun 1.2.14 < required 1.3.0 and cannot parse lockfile version 2. |

### Reproduce the PoCs

```sh
cd /projects/sandbox/evmbench-all-solo-2026-12-17/runs/2024-02-althea-liquid-infrastructure/ultrafuzz/fuzz
source /projects/sandbox/evmbench-all-solo-2026-12-17/tools.env
mkdir -p ../tmp-home ../tmp-config ../tmp
export HOME=../tmp-home XDG_CONFIG_HOME=../tmp-config TMPDIR=../tmp
forge test --match-test 'test_' -vv
FOUNDRY_FUZZ_RUNS=64 forge test --match-test 'testFuzz_holderSetHasNoDuplicates' -vv
FOUNDRY_INVARIANT_RUNS=32 FOUNDRY_INVARIANT_DEPTH=25 forge test --match-test 'invariant_holdersAreUniqueAndNonZero' -vv
```

The fuzz and invariant commands intentionally exit non-zero because they expose the confirmed defects.

## Limits

- No real Ultrafuzz launch, continuation or result-collection path ran: the installed Bun is too old, the runner build failed, Docker exited 125 on the read-only container storage, Modal credentials/CLI were absent, and no model-provider credential was available.
- No subagents were spawned, as required by this solo audit. The 86 independent Pareto hunters, 20 verifier shards, six appeal reviewers and eight independent property lenses therefore did not run; their stages were reduced to inline source review, target-derived properties, deterministic PoCs and local fuzzing.
- Pinned external property-reference snapshots were not supplied or fetched, so the property work is target-derived only.
- Recon, Chimera, Echidna and Medusa were not installed. The campaign used Foundry's fuzzer and invariant runner instead.
- A clean bounded campaign would not constitute proof; conversely, the two failing property campaigns are direct counterexamples to the stated holder and distribution properties.
