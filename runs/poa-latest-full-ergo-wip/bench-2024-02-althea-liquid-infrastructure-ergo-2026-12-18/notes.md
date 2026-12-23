# Liquid Infrastructure system map

## Scope and source layout

`gap.json` lists 57 functions in two deployable gap contracts, compiled with Solidity 0.8.12:

- `liquid-infrastructure/contracts/LiquidInfrastructureERC20.sol`: the allowlisted revenue-share ERC20, its distribution accounting, and custody/control of managed revenue NFTs.
- `liquid-infrastructure/contracts/LiquidInfrastructureNFT.sol`: a single-token ERC721 representing a Liquid Infrastructure account and holding that account's ERC20 revenue.

The third protocol source is the inherited helper `liquid-infrastructure/contracts/OwnableApprovableERC721.sol`. OpenZeppelin ERC20, ERC20Burnable, ERC721, ERC721Holder, Ownable, Context, ReentrancyGuard, Math, and their interfaces provide the remaining inherited behavior. Test contracts and `Test*` helpers are outside the protocol scope. Citations below use repository-relative Solidity paths and the extracted source line numbers.

The project documentation describes two deployment settings:

- On Althea-L1, an x/microtx Cosmos module supplies revenue and interprets the NFT threshold/recovery interface. Those modules and EVM/Cosmos interactions are outside scope.
- On other EVM chains, a network maintainer periodically transfers revenue into each NFT; the EVM contracts then handle custody and distribution.

The build completed successfully for 25 files with Solc 0.8.12. Compiler/linter diagnostics are retained in `asktest/build.log` for the later question-generation stage; this map does not classify them.

## Contracts and state

### LiquidInfrastructureERC20

An ERC20 investment/revenue-share token. Holding it represents a proportional claim on distributions of configured revenue ERC20s. The contract can own one or more `LiquidInfrastructureNFT` account tokens, collect their ERC20 balances, and push distributions to its holder list rather than requiring holders to claim.

| State | Purpose |
| --- | --- |
| `ManagedNFTs` (public address array) | NFT contracts whose account token is intended to be owned and managed by this ERC20. Also used as the withdrawal work list. |
| `HolderAllowlist` (public mapping) | KYC/receiver allowlist used by holder administration and the transfer hook. |
| `distributableERC20s` (private address array) | Revenue tokens included in each distribution. Set at construction and replaceable by the ERC20 owner. |
| `erc20EntitlementPerUnit` (private uint array) | Per-token, per-share entitlement calculated when a distribution starts; cleared when it ends. |
| `holders` (private address array) | Recipient set maintained by ERC20 transfer hooks and iterated during distribution. |
| `nextDistributionRecipient` (internal uint) | Cursor allowing a distribution to resume across calls. |
| `nextWithdrawal` (private uint) | Cursor allowing managed-NFT withdrawals to resume across calls; reset to zero after the last NFT. |
| `LastDistribution`, `MinDistributionPeriod` (public uints) | Block-number clock and minimum spacing between distribution starts. |
| `LockedForDistribution` (public bool) | Global ERC20 transfer/mint/burn lock while a started distribution is being paid. |
| `Version` (public constant) | Contract version, currently 1. |

#### Holder administration and transfer accounting

- `approveHolder(address)` and `disapproveHolder(address)` are ERC20-owner operations over `HolderAllowlist`; `isApprovedHolder(address)` and the public mapping expose membership (`LiquidInfrastructureERC20.sol#L96-L109`).
- `_beforeTokenTransfer(from,to,amount)` requires that no distribution is in progress, requires a nonzero recipient to be allowlisted, applies the mint/burn timing rule when either side is the zero address, and appends `to` to `holders` when its pre-transfer balance is zero (`#L121-L150`).
- `_afterTokenTransfer(from,to,amount)` scans `holders` and removes `from` by swap-and-pop when its post-transfer balance is zero (`#L158-L179`).
- Consequently the holder array follows zero/nonzero balance transitions observed by the ERC20 hooks. Distribution reads the array rather than maintaining a separate claim mapping.
- `approve`, `transfer`, `transferFrom`, allowance helpers, metadata getters, ownership functions, and the burn entry points come from OpenZeppelin ERC20/ERC20Burnable/Ownable. `ERC721Holder` supplies the callback needed to receive an NFT by safe transfer.

#### Distribution lifecycle

`distributeToAllHolders()` is a convenience wrapper that calls `distribute(holders.length)` when the holder array is nonempty (`#L184-L190`). `distribute(uint256 numDistributions)` is permissionless and processes a caller-selected number of holder entries (`#L198-L237`):

1. If no distribution is active, it checks `_isPastMinDistributionPeriod()` and calls `_beginDistribution()`.
2. `_beginDistribution()` sets `LockedForDistribution`, clears any old entitlement array, reads this contract's balance of every configured revenue token, divides each balance by the ERC20 `totalSupply()`, stores the resulting per-unit entitlements, resets the recipient cursor to zero, and emits `DistributionStarted` (`#L257-L281`).
3. The outer loop resumes at `nextDistributionRecipient`. For each allowlisted recipient, the inner loop computes `erc20EntitlementPerUnit[j] * balanceOf(recipient)` for every configured token. A successful `transfer` records that amount in the recipient's `receipts`; a false return leaves the corresponding receipt at zero and does not revert the batch (`#L212-L231`).
4. The cursor is saved after each batch. Reaching `holders.length` calls `_endDistribution()`, which deletes the entitlement array, clears the transfer lock, records `LastDistribution = block.number`, and emits `DistributionFinished` (`#L233-L237`, `#L286-L295`).

`_isPastMinDistributionPeriod()` returns false when total supply or the holder array is empty; otherwise it compares `block.number - LastDistribution` with `MinDistributionPeriod` (`#L243-L250`). `_beforeMintOrBurn()` requires that this predicate be false (`#L152-L156`). Thus the documented operating sequence is to finish a due distribution before changing supply, while an active distribution blocks all transfers, mints, and burns.

`mint` is ERC20-owner-only. `burn` and allowance-consuming `burnFrom` come from ERC20Burnable. The convenience entry points behave as follows (`#L301-L350`):

- `mintAndDistribute(account,amount)`: owner-only; if the minimum period has elapsed, first attempts an all-holder distribution, then mints.
- `burnAndDistribute(amount)`: caller burns its own tokens after an all-holder distribution when due.
- `burnFromAndDistribute(account,amount)`: caller uses an ERC20 allowance after an all-holder distribution when due.

All three convenience functions call `distributeToAllHolders()` in one transaction when a distribution is due; `distribute` itself also supports partial batches.

#### Managed NFT custody and revenue collection

- The constructor copies the supplied managed-NFT array, initializes the holder allowlist, distribution clock and period, and distributable token list (`#L443-L479`).
- `addManagedNFT(nftContract)` is owner-only. It reads the NFT's `AccountId()` and then `ownerOf(AccountId)`, requires the ERC20 contract to be that owner, appends the address to `ManagedNFTs`, and emits `AddManagedNFT` (`#L394-L403`).
- `withdrawFromManagedNFTs(numWithdrawals)` is permissionless and blocked only while a distribution is active. It resumes at `nextWithdrawal`, processes up to the requested count, and for each managed NFT reads `getThresholds()` and passes the returned token-address array to `withdrawBalancesTo(..., address(this))`. It saves the cursor and emits withdrawal events; after the last NFT it resets the cursor to zero (`#L360-L386`).
- `withdrawFromAllManagedNFTs()` passes the current `ManagedNFTs.length` to the same routine (`#L353-L356`). The threshold token list therefore also serves as the list of balances the ERC20 attempts to collect.
- `releaseManagedNFT(nftContract,to)` is owner-only and non-reentrant. It reads `AccountId()`, transfers that ERC721 from the ERC20 contract to `to`, then finds and swap-and-pop removes the NFT address from `ManagedNFTs` (`#L408-L434`).
- `setDistributableERC20s(address[])` is owner-only and replaces the token list used by subsequent distributions (`#L437-L440`). This list is distinct from each NFT's threshold list.

### LiquidInfrastructureNFT

An ERC721 with one account token, constant `AccountId = 1`, minted to the deployer in the constructor. No second mint entry point exists in the protocol source. Its metadata is formed from the supplied Althea account name (`LiquidInfrastructureNFT.sol#L49-L81`). The contract is both a transferable control NFT and a custody address for ERC20 revenue.

| State | Purpose |
| --- | --- |
| `thresholdErc20s` (private address array) | Tokens for which Althea-L1 x/microtx maintains operating balances in the associated x/bank account. On other chains this array is also the default list used by the managing ERC20 when collecting balances. |
| `thresholdAmounts` (private uint array) | Per-token operating balance thresholds intended for x/microtx; not used as EVM withdrawal amounts. |
| `AccountId` (public constant) | The sole ERC721 token ID, 1, used by the ownership/approval modifiers. |
| `Version` (public constant) | Contract version, currently 1. |

- `getThresholds()` returns both arrays (`#L90-L100`).
- `setThresholds(newErc20s,newAmounts)` requires equal lengths, replaces both arrays, and emits `ThresholdsChanged`; only the token owner or an ERC721-approved caller may call it (`#L111-L129`).
- `withdrawBalances(erc20s)` sends the NFT contract's full current balance of each listed token to `ownerOf(AccountId)` (`#L139-L147`, `#L186-L200`).
- `withdrawBalancesTo(erc20s,destination)` sends those balances to a caller-selected destination and has the same owner-or-approved access rule (`#L157-L168`). Zero balances are skipped; otherwise it calls ERC20 `balanceOf(address(this))` and `transfer(destination,balance)`, requires a true return, and records amounts in `SuccessfulWithdrawal` (`#L186-L202`).
- `recoverAccount()` is restricted to the token owner, not merely an approved operator, and emits `TryRecover` (`#L223-L225`). The docs describe an asynchronous x/microtx response that converts x/bank balances and later emits/records `SuccessfulRecovery`; no EVM token movement occurs inside `recoverAccount` itself.
- Standard ERC721 transfer, safe-transfer, approval, operator approval, ownership, metadata, and interface behavior comes from OpenZeppelin ERC721.

### OwnableApprovableERC721

This abstract helper derives protocol permissions from ERC721 state:

- `onlyOwner(tokenId)` requires `ERC721(this).ownerOf(tokenId) == _msgSender()` (`OwnableApprovableERC721.sol#L20-L26`).
- `onlyOwnerOrApproved(tokenId)` uses ERC721's `_isApprovedOrOwner(_msgSender(),tokenId)` and therefore admits the owner, a token-approved address, or an operator approved for all (`#L31-L39`).
- `LiquidInfrastructureNFT` uses the first for `recoverAccount` and the second for `setThresholds`; its withdrawal functions repeat the `_isApprovedOrOwner` check explicitly.

## Roles and trust model

| Actor/role | On-chain powers and documented responsibility |
| --- | --- |
| ERC20 `owner` | Administers holder allowlist and minting; sets managed NFT membership and distributable token list; can release a managed NFT to another address; inherits ERC20 ownership transfer/renunciation. The docs assign KYC and revenue-token vetting to this side of the protocol. |
| ERC20 approved holders | May receive and hold the revenue-share token. Receiver allowlist status is checked on every nonzero-recipient transfer, including mint recipients. A holder can transfer while unlocked, burn its own balance, approve spenders, and call permissionless distribution/withdrawal functions. |
| ERC20 approved spenders | May move tokens within ERC20 allowances and invoke `burnFrom`/`burnFromAndDistribute`; receiving still depends on the receiver allowlist. |
| Distribution/withdrawal callers | Any caller may advance a distribution once its block-period condition is met, choose batch sizes, and advance revenue withdrawals from managed NFTs. These roles do not select entitlement rates: `_beginDistribution` fixes them from balances and supply at the start. |
| NFT token owner | Controls token ID 1 and therefore threshold changes, both withdrawal destinations, and account recovery. In the managed configuration this owner is the ERC20 contract. |
| NFT-approved address / operator | May change thresholds and withdraw balances through `onlyOwnerOrApproved` or the equivalent explicit check, but may not call owner-only `recoverAccount`. Standard ERC721 approvals delegate these powers. |
| Revenue senders | On Althea-L1, x/microtx is documented to deliver excess revenue automatically. Elsewhere, the network maintainer is responsible for transferring earned ERC20 revenue to the NFT. |
| Revenue ERC20 contracts | Supply `balanceOf` and `transfer` behavior to both NFT withdrawals and ERC20 distributions. The docs say stablecoins are expected and tokens are vetted/opted into, with non-standard/rebasing tokens avoided. |
| Althea-L1 Cosmos modules | Interpret thresholds and recovery events and hold/move x/bank balances. They are trusted deployment context, not auditable EVM code in this run. |

Important trust boundaries are the separation between ERC20 ownership and ERC721 account-token ownership, the delegation created by ERC721 approvals, and the reliance on external ERC20 implementations for accurate balance/transfer semantics. The two owner roles coincide for a managed NFT only because the ERC20 contract holds token ID 1.

## Value flows

### 1. Revenue into an NFT

- **Althea-L1:** x/microtx uses `thresholdErc20s`/`thresholdAmounts` as operating-balance instructions and delivers excess value as ERC20 tokens to the NFT. `recoverAccount()` instead asks the module to sweep x/bank balances asynchronously.
- **Other EVM chains:** an external maintainer transfers revenue ERC20s directly to the NFT contract.
- Incoming NFT ownership is separate from ERC20 revenue: a deployer or prior owner can transfer token ID 1 to the ERC20 contract using ordinary ERC721 transfer/safe-transfer mechanics.

### 2. NFT custody to owner or manager

- The token owner calls `withdrawBalances(tokens)` to send full listed balances to itself, or the owner/approved caller uses `withdrawBalancesTo(tokens,destination)` to choose another destination.
- For a managed NFT, the ERC20 calls `withdrawBalancesTo(tokens,address(this))`; it obtains `tokens` from that NFT's `getThresholds()` and thus aggregates revenue into ERC20 custody before distribution.
- `recoverAccount` moves no EVM tokens in its own transaction. The documented later recovery delivery arrives at the NFT and uses the ordinary withdrawal path afterwards.

### 3. ERC20 distribution to holders

- The ERC20 owner configures which revenue token addresses are distributable. NFT threshold lists and ERC20 distribution lists are independent configuration.
- At distribution start, the ERC20's current balance of each configured token becomes the distributable pool; `balance / totalSupply` fixes the per-unit entitlement with Solidity integer division.
- Each recipient's payout is the fixed per-unit entitlement multiplied by its current ERC20 balance at the time its batch entry executes. Transfers are push payments in the configured revenue tokens; there is no separate holder claim contract.
- Distribution can span calls. `LockedForDistribution` prevents holder-balance changes until the cursor reaches the end, while batch callers choose how many entries to process.

### 4. ERC20 supply and holder movement

- The owner mints to allowlisted receivers. Holders or approved spenders burn, and the convenience functions can first finish a due distribution so supply changes do not occur mid-distribution.
- Ordinary transfers move the revenue-share token only between allowlisted nonzero recipients. Burns have the zero address as recipient and therefore do not require an allowlisted burn recipient.
- Transfer hooks update the `holders` distribution array on zero/nonzero balance transitions. This array, not a separate registry of claims, determines who is visited by later distributions.

### 5. Managed NFT release

- The ERC20 owner calls `releaseManagedNFT`; token ID 1 leaves ERC20 custody for the selected recipient and that NFT address leaves `ManagedNFTs`.
- Subsequent revenue withdrawals and distributions no longer include the released NFT merely by virtue of the old managed entry. Ownership and any future revenue transfer follow the ERC721 and revenue-token contracts.

## Cross-contract reads and calls

| Caller | Callee/state read | Direction and purpose |
| --- | --- | --- |
| `LiquidInfrastructureERC20.addManagedNFT` | `LiquidInfrastructureNFT.AccountId()` then `ownerOf(AccountId)` | Reads account-token identity and confirms the ERC20 contract owns it before recording the NFT as managed. |
| `LiquidInfrastructureERC20.withdrawFromManagedNFTs` | `LiquidInfrastructureNFT.getThresholds()` | Reads the token-address/threshold arrays; the address array becomes the withdrawal work list, while thresholds are not used as EVM withdrawal amounts. |
| Same | `LiquidInfrastructureNFT.withdrawBalancesTo(tokens,address(this))` | Calls the managed NFT as its token owner and moves full listed ERC20 balances into ERC20 custody. |
| `LiquidInfrastructureERC20.releaseManagedNFT` | `AccountId()` and ERC721 `transferFrom(address(this),to,id)` | Transfers control NFT ID 1 out of ERC20 custody. |
| External NFT safe transfer into ERC20 | Inherited `ERC721Holder.onERC721Received` | Allows the ERC20 contract to receive the ownership NFT before `addManagedNFT`. |
| `LiquidInfrastructureERC20._beginDistribution` | Each configured ERC20's `balanceOf(address(this))` | Reads revenue balances used to calculate per-unit entitlements. |
| `LiquidInfrastructureERC20.distribute` | `this.balanceOf(recipient)` and configured ERC20 `transfer(recipient,entitlement)` | Reads holder balances and pushes revenue-token payouts; successful calls populate receipt amounts. |
| ERC20 transfer hooks | `this.balanceOf(to)` / `this.balanceOf(from)` | Self-calls used to maintain the holder array around transfers, mints, and burns. |
| `LiquidInfrastructureNFT.withdrawBalances` | ERC721 `ownerOf(AccountId)` | Resolves the default revenue destination to the current account-token owner. |
| `LiquidInfrastructureNFT` withdrawal internals | Configured ERC20 `balanceOf(address(this))`, then `transfer(destination,balance)` | Converts NFT-held revenue into tokens at the selected destination and requires a true transfer result. |
| `OwnableApprovableERC721` checks | ERC721 `ownerOf` and `_isApprovedOrOwner` | Derive NFT administration permissions from current ownership and approvals. |

There is no on-chain price oracle or external pricing dependency. The principal cross-contract state dependencies are NFT ownership/approval state, NFT threshold token addresses, ERC20 balances, and revenue-token transfer return values.

## Build and deployment relationships

- A `LiquidInfrastructureNFT` can exist independently: its deployer receives token ID 1 and can manage thresholds, withdrawals, recovery, and ERC721 transfers directly.
- A `LiquidInfrastructureERC20` can be deployed with an initial managed-NFT list, allowlist, distribution period, and revenue-token list. The documented managed setup has the ERC20 contract own each NFT's token ID 1, so the ERC20 is both the NFT owner and the entity that calls its withdrawal interface.
- Multiple NFTs can feed one ERC20, and one ERC20 can distribute multiple configured ERC20 revenue tokens. The contracts use arrays and resumable cursors for both NFT withdrawals and holder distributions rather than a single global settlement transaction.