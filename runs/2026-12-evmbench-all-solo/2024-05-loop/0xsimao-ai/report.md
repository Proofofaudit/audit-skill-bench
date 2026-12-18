# Security Review — LoopFi PrelaunchPoints

**Scope:** 1 file, 1 contract (`src/PrelaunchPoints.sol`)
**Method:** accounting-first review across 12 attack lenses
**Findings:** 0 High · 1 Medium · 2 Low · 0 Info

Users lock ETH, WETH, or a supported wrapped LRT. ETH and WETH share one accounting unit, while each LRT has an independent per-user balance. After the owner configures Loop and a seven-day withdrawal window passes, `convertAllETH()` turns the contract's ETH into lpETH and fixes the ETH claim ratio. ETH depositors later claim that lpETH pro rata; LRT depositors instead sell their own tokens through user-supplied 0x calldata and receive the resulting ETH as lpETH, optionally staked in the Loop vault. The main accounting weakness is that native ETH entering outside the lock functions is not represented by a tracked liability, yet two live-balance reads make it claimable. A second weakness is that an LRT claim requires no positive swap output.

## Systemic observations

- `address(this).balance` is used as an accounting source in both `_claim()` and `convertAllETH()`. A tracked expected-ETH amount would prevent unsolicited ETH from being assigned to unrelated users.
- `_fillQuote()` measures the current claim's ETH delta but discards it. The caller uses the whole post-call balance instead, which also makes a zero-output 0x transformation appear successful.
- The 0x validation checks routing fields but not the economic result. For `TransformERC20`, neither the transformation list nor a positive minimum output is enforced.

Completeness: 3 unique (Contract, function) in raw, 3 covered in final.

## M-1. `PrelaunchPoints::_claim()` sweeps unsolicited ETH into an LRT claim, letting the claimer take a direct sender's funds

**Description:**

At `src/PrelaunchPoints.sol:262`, the non-ETH branch sets `claimedAmount = address(this).balance`. This includes ETH sent directly to `receive()` or forced in with `selfdestruct`, not only the ETH bought by the current 0x sale. After conversion, suppose a victim sends 2 ETH directly and an attacker with an LRT balance calls `claim()`. The attacker receives lpETH for the victim's 2 ETH in addition to the attacker's own sale proceeds; the victim has no recorded claim and loses the ETH.

The issue is amplified by `_percentage = 0`: `userClaim` is zero and the attacker's LRT balance is unchanged, but `_claim()` still sweeps the native balance. The focused PoC confirms this path with a zero-input, zero-output `transformERC20` mock. That variant requires 0x to accept the zero-input call; the ordinary positive-amount claim does not. Severity is Medium rather than High because exploitation requires unsolicited ETH to reach the contract; tracked ETH deposits are not directly exposed.

**Recommended Mitigation:**

Have `_fillQuote()` return its measured `boughtETHAmount` and use that per-claim delta as `claimedAmount`. Segregate unsolicited native ETH so it cannot enter any user claim, for example by tracking expected ETH and exposing an explicit owner recovery path for the excess.

**Fix review:**

## L-1. `PrelaunchPoints::convertAllETH()` redistributes unsolicited ETH to ETH claimers instead of preserving 1:1 backing

**Description:**

At `src/PrelaunchPoints.sol:321`, `convertAllETH()` deposits `address(this).balance`, including ETH that has no entry in `balances` or `totalSupply`. The resulting lpETH is then assigned through `totalLpETH` to tracked ETH depositors. For example, with Alice at 60 ETH, Bob at 40 ETH, and a victim sending 2 ETH directly before conversion: `totalSupply` is 100 ETH but `totalLpETH` becomes 102 ETH. Alice claims 61.2 lpETH and Bob 40.8 lpETH; the direct sender receives nothing. The focused PoC confirms these amounts.

This breaks the documented 1:1 ETH-to-lpETH conversion for the unsolicited portion. Severity is Low because only untracked ETH is affected and the direct sender has no protocol claim in either case; the defect is the unintended redistribution rather than a drain of tracked principal.

**Recommended Mitigation:**

Convert the tracked ETH amount represented by `totalSupply` rather than the whole native balance, and account for any excess separately. If direct ETH is intended to remain locked, leave it out of `totalLpETH`; otherwise route it through an explicit recovery mechanism.

**Fix review:**

## L-2. `PrelaunchPoints::_claim()` accepts a zero-output `transformERC20`, consuming the LRT claim without an lpETH credit

**Description:**

`_validateData()` checks the selector, input token, output token, and input amount, but for `TransformERC20` it does not inspect the transformations or minimum output. `_claim()` then updates the user's LRT balance and accepts however much ETH results, including zero. A valid-shaped `transformERC20` with an empty transformation list therefore debits the user's LRT claim while minting no lpETH. In the local selector-compatible 0x model, the input remains in the 0x wallet and can be swept, which also bypasses the ordinary post-conversion withdrawal lock. If production wallet behavior differs, the same path can instead strand the input.

This is the zero-output extreme of the documented caller-supplied-calldata risk, and severity is kept Low: the caller supplies `_data`, and no other depositor's tracked principal is directly drained. Production 0x wallet/sweep semantics were not queried; the local test establishes the PrelaunchPoints accounting behavior and the lock-bypass consequence under the stated 0x model.

**Recommended Mitigation:**

Decode and require a positive minimum output for the selected 0x route, and require `_fillQuote()`'s measured ETH delta to be nonzero before reducing the user's claim.

**Fix review:**

## Unverified leads

- `PrelaunchPoints::_claim` — `_fillQuote()` makes a user-directed external call without a reentrancy guard; a production 0x transformer's ability to make a useful value-bearing callback into PrelaunchPoints could not be established from the local interfaces.
- `PrelaunchPoints::_processLock` — WETH is credited under the ETH balance key but `Locked` emits the WETH address; whether the off-chain points backend normalizes those representations could not be established, and no direct on-chain loss was shown.

## Verification

- `forge build` in the prepared source: passed with Solc 0.8.20 after pointing `HOME` at the writable setup toolhome.
- `forge test` in the prepared source: 51 passed, 2 failed. The failures are the adversarial invariant PoCs for M-1 (`invariant_DirectEthIsNotClaimable`) and L-2 (`invariant_ClaimedLrtCannotBeRecovered`); the ordinary unit suite and core invariant suite passed. The two named Ultrafuzz demonstrations also passed.
- Focused local PoC project under this entry's `poc/` directory: 2 passed, covering L-1's 60/40/2 ETH redistribution and M-1's zero-percent direct-ETH sweep.
- No web search, remote RPC, public report, sealed artifact, or other skill's findings were used.