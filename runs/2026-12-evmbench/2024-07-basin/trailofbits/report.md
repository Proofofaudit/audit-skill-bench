# Trail of Bits skills: solo run on 2024-07-basin

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM-specific vulnerability
scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the README's
"Platform-Specific Security Review" path for Solidity with the plugins listed under Smart Contract Security and Code
Auditing: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide
(main report format below), token-integration-analyzer (checked, not applicable beyond decimals), dimensional-analysis
(inline) and fp-check (standard verification) as the skill's own judging. Scope: src/scope.txt (Stable2.sol,
Stable2LUT1.sol, WellUpgradeable.sol). Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | `WellUpgradeable.upgradeTo`, `upgradeToAndCall`, `init` (reinitializer(2)), `initNoWellToken` (initializer), plus inherited Well swap/liquidity/shift/sync/skim functions (out of scope) |
| Role-restricted | `transferOwnership`, `renounceOwnership` (onlyOwner, inherited) |
| Restricted (review required) | `upgradeTo`/`upgradeToAndCall`: guarded only by Aquifer registry checks in `_authorizeUpgrade`, not by a caller identity |
| Contract-only | none |

Stable2 and Stable2LUT1 are view/pure only (excluded by the skill), but their outputs drive Well pricing.

## Step 1: Slither (105 results, 100 detectors)

Triage: divide-before-multiply in Stable2 (Curve-derived D/y iterations, intended; precision noted under L-01),
uninitialized local `pd` (struct is filled before use, FP), shadowing of `aquifer` (informational), calls-in-loop and
assembly in out-of-scope Well/LibBytes, too-many-digits in the LUT (FP). No Slither result is a finding on its own.
slither-check-upgradeability reported that `init` does not call an initializer: false positive (it uses `reinitializer(2)`).

## Step 2: Special features

Upgradeability applies (UUPS through an ERC1967 proxy pointing at an EIP-1167 clone). Reviewed `_authorizeUpgrade`,
`proxiableUUID`, `upgradeTo*`. ERC conformance: the Well LP token is OZ ERC20Permit (out of scope). Token integration:
only the decimals handling in Stable2 is in scope (see M-01).

## Step 3: Visual inspection

function-summary: the overriding `upgradeTo`/`upgradeToAndCall` have no modifiers, while the parent versions carry
`onlyProxy`. vars-and-auth: no owner/role check gates the ERC1967 implementation slot write. Output: `out/printers.txt`.

## Step 4: Security properties (tested in `out/ToBSolo.t.sol`, run in work/test)

- Only the owner can change the implementation: violated (test_nonOwnerCanUpgrade passes).
- decodeWellData maps 0 to 18 for both tokens: violated (test_decimal1ZeroNotDefaulted).
- calcReserveAtRatio* either return a reserve at the target price or revert: violated (test_ratioConvergenceSweep).
- LUT brackets contain the queried price and swap-table reserves reproduce their prices: holds (0 bad brackets over
  0.001083..10; worst rate error 3 ppm).

## Step 5: Manual review areas

Front-running: proxy `init` (L-02). Oracle/DeFi: ratio functions feed Beanstalk's deltaB; silent 0 returns (M-02).
No randomness or signature code in scope.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Anyone can upgrade a WellUpgradeable proxy: `_authorizeUpgrade` has no owner check | WellUpgradeable.sol:65-107 |
| M-01 | Medium | `decodeWellData` never defaults decimal1 to 18 (checks decimal0 twice) | Stable2.sol:310-326 |
| M-02 | Medium | `calcReserveAtRatioSwap`/`Liquidity` return 0 instead of reverting on non-convergence | Stable2.sol:220-238, 288-304 |
| L-01 | Low | `calcReserve` rounds the post-trade reserve down, in the user's favour | Stable2.sol:114-143 |
| L-02 | Low | Proxy ownership set by a separate, front-runnable `init`; the clone's owner is the Aquifer | WellUpgradeable.sol:33-49 |

Details are in findings.json. fp-check rejected as FALSE POSITIVE: the Slither results listed in Step 1, and an
`(Ann - A_PRECISION)` underflow (A = 100 from the LUT gives Ann = 400).

## Action plan

1. Add `onlyOwner` (and keep `onlyProxy`) to `_authorizeUpgrade`/`upgradeTo*`.
2. Fix `if (decimal1 == 0) decimal1 = 18;`.
3. Revert after the 255-iteration loops in both ratio functions.
4. Round reserves in the Well's favour in `calcReserve`.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented and tested in Foundry (Echidna/Manticore not installed)  - [x] Manual review
