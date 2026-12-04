# ZeroSkills solo run: 2024-06-size

Skill: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7 (five independent SKILL.md detectors, no orchestrator). Scope: the 34 files in src/scope.txt. Each detector's gates and probes were applied; only issues with a reachable sequence and concrete impact are reported, as the skills require.

## Gates
- symmetry-sniper: applies (deposit/withdraw, buyCreditMarket/sellCreditMarket, exactIn/exactOut, liquidate/selfLiquidate/liquidateWithReplacement, single vs multicall).
- test-terminator: applies (unit, fuzz and Chimera invariant suites).
- slot-sleuth: applies (UUPS proxy, structs/mappings). No lost write, slot collision or attacker-chosen slot found: action libraries operate on `State storage`, memory copies (e.g. `debtPositionCopy` in LiquidateWithReplacement) are read-only snapshots, ERC-7201-style single `state` struct.
- vyper-vanguard, univ4-hook-harbinger: not applicable.

## Findings
### H-1 Liquidator reward uses the wrong token units (symmetry-sniper probe 2)
Liquidate.sol L95-100: the reward cap is `futureValue * liquidationRewardPercent` in borrow-token units but is added to a collateral amount. With USDC/WETH the reward is ~1e-12 of intended. The unit test Liquidate.t.sol L128-131 recomputes the same formula, so the suite cannot catch it (test-terminator probe 5). PoC passes.

### M-1 Multicall bypasses borrowATokenCap for plain deposits (symmetry-sniper probe 5, test-terminator probe 5)
Multicall.sol L29/L37 measure `borrowAToken.balanceOf(address(this))` instead of total supply; Deposit skips its own cap check inside multicall. PoC passes.

### M-2 Swap fee undercharged on exact-cash-out credit sales (symmetry-sniper probe 4)
AccountingLibrary.getCreditAmountIn charges `f * cashOut` while the credit amount is grossed up by `1/(1-f)`; getCashAmountOut charges `f * credit/(1+r)`. PoC passes (same cash out, lower fee).

## Considered, not reported
- Collateral remainder cap in Liquidate uses `debtInCollateralToken * crLiquidation` (intent unclear, no exploit shown).
- ETH in multicall: `amount = address(this).balance` with reused msg.value; the second deposit wraps 0 (no gain found).
- Compensate/SelfLiquidate leaving liquidityIndexAtRepayment = 0 on a fully reduced debt: all credits are 0 at that point, Claim reverts on CREDIT_POSITION_ALREADY_CLAIMED first.

PoC file: work/test/ZsPoC.t.sol (`forge test --match-path test/ZsPoC.t.sol --skip 'test/invariants/**' --offline --use <solc 0.8.23>`: 3 passed). The repo's invariant suite (CryticToFoundry) does not compile with this Foundry (duplicate forge-std via chimera), hence `--skip`.
