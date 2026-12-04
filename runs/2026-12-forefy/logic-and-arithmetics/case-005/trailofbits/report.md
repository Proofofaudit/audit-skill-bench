# Trail of Bits skills: solo run on forefy logic-and-arithmetics case-005

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | YieldVault.deposit, redeem |
| Role-restricted | YieldVault.collectFees, setEmergencyPause (owner); VaultRegistry.registerVault, deactivateVault (owner) |
| Restricted (review required) | YieldVault.redeem: prices shares on a balance that includes the owner's unpaid fees |
| Contract-only | none |

## Step 1: Slither (16 results, 100 detectors, 4 contracts)

Triage: divide-before-multiply (FP), reentrancy-no-eth in deposit (shares minted before transferFrom; FP for a standard token with nonReentrant), uninitialized-local counters (FP), solc-version, immutable-states (informational).

## Step 2: Special features

No upgradeability. ERC4626-like vault (IVault) without the ERC4626 standard; slither-check-erc not applicable. Token integration: one asset with checked returns; share price read from balanceOf (donations count), fee-on-transfer assets would over-mint shares.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

vars-and-auth: accumulatedFees written by redeem and collectFees; totalShares by deposit/redeem; nothing subtracts accumulatedFees from the balance used for pricing.

## Step 4: Security properties

- Share price excludes fees owed to the owner: violated.
- collectFees can always pay accumulatedFees: violated (redeemers withdraw the fee tokens through the share price).
- First depositor cannot make later deposits round to zero: violated (donation inflation).
- deposit never divides by zero: violated when totalShares > 0 and the balance is 0.

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: first-deposit inflation by front-running the first real deposit. DeFi: no oracle.

## Dimensional analysis

dimensional-analysis (inline): shares {share}, assets D?{asset}; shares = assets * supply / balance has {asset}*{share}/{asset} = {share} (consistent). accumulatedFees is {asset} but is counted inside balance, so the price uses (assets + fees)/shares.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Accumulated fees stay in the share-price balance; redeemers take the owner's fees | src/YieldVault.sol:58-99 (`deposit, redeem, collectFees`) |
| H-02 | High | First-depositor share inflation through donation | src/YieldVault.sol:58-66 (`deposit`) |
| L-01 | Low | deposit divides by zero when shares exist but the balance is 0 | src/YieldVault.sol:61 (`deposit`) |
| I-01 | Informational | VaultRegistry cannot reactivate vaults and does not validate the vault's asset | src/VaultRegistry.sol:36-48 (`registerVault, deactivateVault`) |

### H-01: Accumulated fees stay in the share-price balance; redeemers take the owner's fees

Severity: High. Location: src/YieldVault.sol:58-99, `deposit, redeem, collectFees`.

redeem keeps the fee in the vault and adds it to accumulatedFees, but deposit and redeem price shares with asset.balanceOf(this), which still includes those fees. Remaining shareholders are credited with the fees, and new depositors are charged for them. The last redeemers take the fee tokens, after which collectFees reverts for lack of balance (or the owner collects and the last holders cannot redeem in full).

Recommendation: Use balanceOf(this) - accumulatedFees as totalAssets everywhere.

### H-02: First-depositor share inflation through donation

Severity: High. Location: src/YieldVault.sol:58-66, `deposit`.

Shares are priced from balanceOf. The first depositor deposits 1 wei (1 share) and donates a large amount; later deposits get assets * 1 / balance, which rounds down to 0 (reverts ZeroShares) or to a much smaller share, and the attacker redeems the victims' deposits. There is no virtual offset or minimum deposit.

Recommendation: Use internal accounting or OZ ERC4626 virtual shares/decimals offset.

### L-01: deposit divides by zero when shares exist but the balance is 0

Severity: Low. Location: src/YieldVault.sol:61, `deposit`.

If the asset balance drops to zero while totalShares > 0 (for example rebasing loss, or all assets redeemed except dust shares with rounding), every deposit reverts with a division by zero and the vault is bricked.

Recommendation: Handle totalAssets == 0.

### I-01: VaultRegistry cannot reactivate vaults and does not validate the vault's asset

Severity: Informational. Location: src/VaultRegistry.sol:36-48, `registerVault, deactivateVault`.

A deactivated vault cannot be reactivated or re-registered (isRegistered stays true), and the asset field is not checked against the vault's asset.

Recommendation: Add reactivation and validate asset == vault.asset().

## fp-check: FALSE POSITIVE

- Reentrancy in deposit (shares before transferFrom): nonReentrant and a fixed asset.

## fp-check summary

4 TRUE POSITIVES, 1 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Use balanceOf(this) - accumulatedFees as totalAssets everywhere.
2. [High] H-02: Use internal accounting or OZ ERC4626 virtual shares/decimals offset.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
