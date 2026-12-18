# Trail of Bits Solo Audit — 2024-02-althea-liquid-infrastructure

## Summary

- **Entry**: `trailofbits`
- **Skill commit**: `c8b882174a4a67ef0ff56ea9eb1f02fd62e764e5`
- **Configured model**: `amazon-ergo`
- **Scope**: `LiquidInfrastructureERC20.sol`, `LiquidInfrastructureNFT.sol`, `OwnableApprovableERC721.sol`
- **Result**: 2 confirmed findings — 1 High, 1 Medium
- **Process status**: `reduced`; the skill's audit-context workflow normally dispatches orientation, per-function, and synthesis subagents. Those stages were run inline in separate passes instead, and all other solo stages completed.

## Findings

### 1. High — Zero-value transfers can duplicate holder entries and steal revenue

**File/lines**: `contracts/LiquidInfrastructureERC20.sol:142-145`, with payment at `:220-224`
**Function**: `_beforeTokenTransfer` / `distribute`
**PoC/test status**: **Confirmed** — `poc/trailofbits-poc.test.ts::pays duplicate holder entries repeatedly and can exhaust distribution`; passed.

Holder membership is inferred from `this.balanceOf(to) == 0`:

```solidity
bool exists = (this.balanceOf(to) != 0);
if (!exists) {
    holders.push(to);
}
```

An approved holder with zero balance can therefore be appended repeatedly by calling `transfer(holder, 0)`. The caller need not be approved or hold any tokens: an ERC20 zero-value transfer from a zero-balance account does not underflow. No minimum transfer amount prevents these calls.

Each duplicate entry is later treated as a distinct holder. Because `distribute` recomputes entitlement from the recipient's current balance for every entry, the same balance is paid once per duplicate:

```solidity
uint256 entitlement = erc20EntitlementPerUnit[j] *
    this.balanceOf(recipient);
```

An approved holder can pre-register an address several times, acquire a balance, and collect multiple shares at the expense of other holders. The overpayment also makes a later transfer revert once the reward balance is exhausted, stopping the cursor before `_endDistribution`; transfers/mints/burns then remain locked unless the owner intervenes to abandon the current token list/distribution.

**Local PoC result**:
1. Alice and Bob were approved with zero balances.
2. A stranger called `transfer(alice, 0)` three times, appending Alice repeatedly.
3. Alice and Bob each received 100 LiquidInfrastructureERC20; the ERC20 contract received 1,000 reward tokens.
4. After two `distribute(1)` calls, Alice had received 1,000 reward tokens and Bob received none. A third call reverted with `ERC20: transfer amount exceeds balance`, leaving `LockedForDistribution == true`.

Even if the owner clears the stuck round by setting an empty token list and finishing it, Alice's excess payment and Bob's loss are not reversed.

**Recommendation**: enforce holder uniqueness with an explicit membership mapping/set and add an address only on its first actual balance acquisition, not based solely on a zero pre-transfer balance. Consider pull-based accounting per unique holder. Additionally, ensure external transfer failure handling cannot leave the distribution permanently stuck; any cursor recovery must preserve fairness.

### 2. Medium — Division before multiplication can zero out and strand revenue

**File/lines**: `contracts/LiquidInfrastructureERC20.sol:275` (entitlement calculation), used at `:222-223`
**Function**: `_beginDistribution` / `distribute`
**PoC/test status**: **Confirmed** — `poc/trailofbits-poc.test.ts::rounds the entire entitlement to zero when rewards are below supply`; passed.

`_beginDistribution` truncates the balance-to-supply ratio before the holder balance is applied:

```solidity
uint256 entitlement = balance / supply;
erc20EntitlementPerUnit.push(entitlement);
```

Then `distribute` computes:

```solidity
uint256 entitlement = erc20EntitlementPerUnit[j] *
    this.balanceOf(recipient);
```

Whenever the reward-token balance is smaller than total LiquidInfrastructureERC20 supply in raw units, the stored entitlement is zero and every holder receives zero. This is realistic across differing decimal scales and for low-value distribution epochs. Even when the quotient is non-zero, the remainder is lost from that round's payments and left for later accounting, so holders are underpaid rather than receiving exact pro-rata amounts. There is no owner rescue function for revenue tokens already held by the ERC20.

**Local PoC result**: with three holders of 1e18 LiquidInfrastructureERC20 each (total supply 3e18) and 2e18 reward tokens in the contract, `distributeToAllHolders()` completed and unlocked distribution but transferred zero to all three holders; the full 2e18 remained in the ERC20 contract.

**Recommendation**: calculate with a full-precision expression such as `(balance * holderBalance) / supply` using checked `mulDiv`, or store a sufficiently scaled fixed-point accumulator with an explicit rounding policy. Track and test dust/remainder behavior across epochs and token decimals.

## Other observations (not counted as confirmed findings)

- Both scoped contracts use raw `IERC20.transfer` rather than SafeERC20. Tokens with no boolean return value may cause ABI-decode reverts, while false returns are treated as non-payment. Zero-value transfers can also revert for some tokens, interrupting distribution. Deployment token lists should be checked explicitly for these behaviors.
- The owner can update `distributableERC20s` while a distribution is locked. Changing list length mid-round can desynchronize it from `erc20EntitlementPerUnit`; changing it to an empty list is a possible (lossy) recovery path for the duplicate-holder lock.
- `ManagedNFTs` constructor entries and later ownership changes are not revalidated before withdrawal.
- The random distribution test does not transfer its NFTs to the ERC20's managed set, so its intended revenue-distribution coverage is largely vacuous.

## Verification and process evidence

- Baseline `hardhat test`: **6 passing**, exit 0. The temporary PoC file and generated graph were removed/relocated afterward.
- Local PoC suite: **2 passing**, exit 0; tests demonstrate both confirmed findings.
- Slither: **66 results — 0 High, 6 Medium, 35 Low, 18 Informational, 7 Optimization**. Five medium reentrancy reports were triaged as not demonstrably exploitable under the distribution lock/trusted managed-NFT configuration; the unused-return report is intentional.
- `slither-check-erc LiquidInfrastructureERC20 --erc erc20`: all checks passed.
- No proxy/upgrade/initializer/delegatecall logic was found. No on-chain/RPC analysis was performed.
- Echidna and Manticore were unavailable; no fuzzing or symbolic-execution claim is made.

Detailed inline audit-context records are in `audit-context/`; entry-point classification is in `entry-points.md`; secure-workflow, guidelines, and token-integration coverage is in `workflow-review.md`.