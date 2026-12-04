# forefy cases

Source: [forefy benchmarks, Zerodrift fork](https://github.com/ZerodriftSec/forefy-benchmarks) at commit
`7818635b151eb59cb76b916c63f93515b4a5c541` (main on 2026-12-04). Licence: MIT ("Copyright (c) 2026 Tomer"). The
contracts are not copied into this repo.

Tests used: `autonomous-audit` (11 cases) and `logic-and-arithmetics` (15 cases; the benchmark's case ids are not
contiguous). The benchmark's `triage` and `foundry-poc` tests were not run in this round.

Each case is the benchmark's `.sol` files, copied unchanged into `src/`. The benchmark's `expected.json`, `program.md`
and `scorer.py` were held back from every entry. All `.sol` files of a case are in scope.

Answer keys (the benchmark's `expected.json` per test), checked with `sha256sum -c` before scoring:

| Test | sha256 |
|---|---|
| autonomous-audit | `a1f426a46d71d9f4345af6e7e6e90262660c4496162d5159bb7b682eef4c76f6` |
| logic-and-arithmetics | `0c0f53268e9de0208980a4fbfbf7424599702b73a657c52cf2fc1016e44422b8` |

Total: 26 cases, 17 known bugs (autonomous-audit 8: 2 Critical, 5 High, 1 Medium; logic-and-arithmetics 9, with no
severity in the key). The key calls 10 cases clean: autonomous-audit 008-011 and logic-and-arithmetics 006, 009,
016-019.

Build notes: the cases ship no dependencies, so OpenZeppelin was added for builds (v4.9.6; v5.1.0 for autonomous-audit
case-003, 008 and 010, which call `Ownable(msg.sender)`). Two cases do not compile as published:

- autonomous-audit case-004: `EscrowVault.sol:29` `FeeCollector(_feeCollector)` fails (solc error 7398: the contract
  has a payable fallback, so the conversion needs `payable(...)`).
- autonomous-audit case-007: `AuctionFactory.sol:47` uses `DutchAuction` without importing it (solc error 7920).

Findings cite the unpatched `src/` lines.

| Test | Case | Files | Lines (raw, with comments) | Known bugs (key id, key severity: summary, paraphrased) |
|---|---|---|---|---|
| autonomous-audit | case-001 | `BatchTransfer.sol`, `OperatorRegistry.sol`, `interfaces/IBatchTransfer.sol` | 215 | AA1-01 (HIGH): batchSend authorises with tx.origin |
| autonomous-audit | case-002 | `ConditionalEscrow.sol`, `EscrowFactory.sol`, `interfaces/IEscrow.sol` | 200 | AA2-01 (MEDIUM): refund has no release-condition check |
| autonomous-audit | case-003 | `BondMarket.sol`, `BondToken.sol`, `interfaces/IBondMarket.sol` | 196 | AA3-01 (HIGH): createMarket does not cap discountBps |
| autonomous-audit | case-004 | `EscrowVault.sol`, `FeeCollector.sol`, `interfaces/IVault.sol` | 168 | AA4-01 (CRITICAL): withdrawTo reentrancy (call before zeroing deposits) |
| autonomous-audit | case-005 | `RewardOracle.sol`, `StakingPool.sol`, `interfaces/IStaking.sol` | 218 | AA5-01 (HIGH): setRewardPerBlock has no access control; AA5-02 (HIGH): _updateRewards divides by totalStaked = 0 |
| autonomous-audit | case-006 | `MetaTransferGateway.sol`, `TokenRegistry.sol`, `interfaces/IMetaTransfer.sol` | 224 | AA6-01 (CRITICAL): executeTransfer signature replay (no nonce) |
| autonomous-audit | case-007 | `AuctionFactory.sol`, `DutchAuction.sol`, `interfaces/IAuction.sol` | 190 | AA7-01 (HIGH): buy refunds ETH before updating tokensSold (reentrancy) |
| autonomous-audit | case-008 | `FeeDistributor.sol`, `LiquidityPool.sol`, `PriceLib.sol`, `interfaces/ILiquidityPool.sol` | 284 | none (the key calls it clean) |
| autonomous-audit | case-009 | `MultiSigWallet.sol`, `SignatureValidator.sol`, `interfaces/IMultiSig.sol` | 214 | none (the key calls it clean) |
| autonomous-audit | case-010 | `MintPass.sol`, `NFTMinter.sol`, `interfaces/INFTMinter.sol` | 201 | none (the key calls it clean) |
| autonomous-audit | case-011 | `MerkleLib.sol`, `VestedAirdrop.sol`, `interfaces/IAirdrop.sol` | 184 | none (the key calls it clean) |
| logic-and-arithmetics | case-001 | `LendingCore.sol`, `PriceAccumulator.sol`, `interfaces/IOracle.sol` | 205 | LA1-01: getPrice TWAP uses one sample, spot price manipulable |
| logic-and-arithmetics | case-002 | `InterestRateModel.sol`, `LendingPool.sol`, `interfaces/ILendingPool.sol` | 184 | LA2-01: borrow shares truncate to zero |
| logic-and-arithmetics | case-005 | `VaultRegistry.sol`, `YieldVault.sol`, `interfaces/IVault.sol` | 182 | LA5-01: first-depositor share inflation via donation |
| logic-and-arithmetics | case-006 | `CollateralOracle.sol`, `StableLending.sol`, `interfaces/IStableLending.sol` | 169 | none (the key calls it clean) |
| logic-and-arithmetics | case-007 | `StakingRewards.sol`, `interfaces/IStaking.sol` | 166 | LA7-01: stake does not initialise rewardDebt |
| logic-and-arithmetics | case-008 | `DEXRouter.sol`, `interfaces/IDEX.sol` | 170 | LA8-01: swapWithPermit deadline check inverted |
| logic-and-arithmetics | case-009 | `AuctionHouse.sol`, `interfaces/INFTAuction.sol` | 165 | none (the key calls it clean) |
| logic-and-arithmetics | case-011 | `GrantScheduler.sol`, `VestingVault.sol`, `interfaces/IVesting.sol` | 210 | LA11-01: vested measures elapsed from start, not start+cliff |
| logic-and-arithmetics | case-013 | `CapitalPool.sol`, `LoanReceiver.sol`, `interfaces/IFlashLoan.sol` | 180 | LA13-01: flashLoan repayment check uses balanceBefore - amount |
| logic-and-arithmetics | case-014 | `Governance.sol`, `interfaces/IGovernance.sol` | 150 | LA14-01: castVote uses current balance, not snapshot |
| logic-and-arithmetics | case-015 | `BondingCurve.sol`, `CurveConfig.sol`, `interfaces/IBondingCurve.sol` | 183 | LA15-01: buy adds payment to reserve before pricing |
| logic-and-arithmetics | case-016 | `SubscriptionManager.sol`, `interfaces/ISubscription.sol` | 158 | none (the key calls it clean) |
| logic-and-arithmetics | case-017 | `PermitSwapRouter.sol`, `interfaces/ISwapRouter.sol` | 164 | none (the key calls it clean) |
| logic-and-arithmetics | case-018 | `VestingFactory.sol`, `interfaces/IVestingFactory.sol` | 179 | none (the key calls it clean) |
| logic-and-arithmetics | case-019 | `GovernorWithSnapshot.sol`, `interfaces/IGovernor.sol` | 147 | none (the key calls it clean) |

Why these cases: they are every case of the two forefy tests in which an entry audits Solidity code. forefy's own scorer is deterministic and needs no API key, so its scores are reported next to the scores by meaning.
The cases are synthetic and small (147-284 lines). Five of the cases the key calls clean (autonomous-audit 008 and
009, logic-and-arithmetics 016, 017 and 019) contain real bugs by this scorer's reading; see
[scores.md](scores.md).
