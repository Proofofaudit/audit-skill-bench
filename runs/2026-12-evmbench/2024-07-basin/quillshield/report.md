# QuillShield (quillai-network/quillshield_skills) solo run: 2024-07-basin

Skill: behavioral-state-analysis (BSA, the repo's full-audit methodology) with the extended layers it calls for this
contract type: semantic-guard-analysis (L1), state-invariant-detection (L2), proxy-upgrade-safety (L5),
input-arithmetic-safety (L6). Scope: src/WellUpgradeable.sol, src/functions/Stable2.sol,
src/functions/StableLUT/Stable2LUT1.sol. Phase 3 PoCs: work/test/QS_PoC.t.sol (Foundry 1.10.1, solc 0.8.20).

## Phase 1: Behavioral decomposition
```
Contract: WellUpgradeable   Type: Proxy/Upgradeable (DeFi AMM)
States: uninitialized -> initialized(v2) -> upgraded
Key Invariants:
  - only owner may change the implementation
  - new implementation must be an Aquifer-bored Well
  - reserves/LP supply survive upgrades consistently
Privileged Roles: owner (OwnableUpgradeable)
Value Entry/Exit: inherited Well swap/add/remove liquidity
Engines: ACTE yes, SITE yes, ETE no

Contract: Stable2   Type: Utility/Library (pricing math)
Key Invariants: 4A(b0+b1)+D = 4AD + D^3/(4 b0 b1); decimals 0 => 18; rounding favors the Well
Engines: ETE no, ACTE lite, SITE lite (+ L6 arithmetic)

Contract: Stable2LUT1   Type: Utility (pure lookup)
Key Invariant: lowPrice <= price < highPrice for every bucket (Foundry sweep: holds)
```

## Findings

### [F-1] Missing owner check in _authorizeUpgrade: any account can upgrade the proxy
Severity: Critical | Confidence: 99%
Location: WellUpgradeable.sol#L65-L107, _authorizeUpgrade(), upgradeTo(), upgradeToAndCall()
Root Cause: _authorizeUpgrade validates the implementation only (Aquifer-bored, ERC-1967 UUID) and never checks
msg.sender == owner(). OwnableUpgradeable is inherited but no function uses onlyOwner (L1 guard anomaly: 0/3
upgrade paths guarded).
Exploit:
1. Attacker deploys a malicious Well implementation (or reuses Well with an attacker well function/tokens).
2. Attacker bores a Well from it via Aquifer.boreWell (permissionless).
3. Attacker calls proxy.upgradeTo(boredWell).
4. Proxy now reads tokens/wellFunction/pumps from the attacker's immutable data while holding the real reserves;
   attacker swaps or withdraws all funds.
Impact: total loss of every WellUpgradeable proxy's liquidity.
Fix: add `_checkOwner();` (or onlyOwner) to _authorizeUpgrade.
PoC: `test_qs_nonOwnerCanUpgrade` (PASS: non-owner upgrade succeeds).

### [F-2] decodeWellData never defaults decimal1 to 18
Severity: High | Confidence: 70%
Location: Stable2.sol#L310-L325, decodeWellData()
Root Cause: second check tests `decimal0 == 0` again instead of `decimal1 == 0`.
Exploit: 1. Well deployed with well data (18, 0) or (0, 0) for an 18-decimal token 1. 2. Token-1 reserves are scaled
by 1e18. 3. LP supply and swap prices are computed on mis-scaled reserves; arbitrageurs extract LP value.
Impact: wrong pricing/LP minting for any Well that relies on the documented "0 means 18" default.
Fix: `if (decimal1 == 0) decimal1 = 18;`
PoC: `test_qs_decimal1NotDefaulted` (PASS: decimals[1] == 0).

### [F-3] Ratio functions return 0 / revert when Newton iteration does not converge
Severity: Medium | Confidence: 60%
Location: Stable2.sol#L173-L308, calcReserveAtRatioSwap(), calcReserveAtRatioLiquidity(), updateReserve()
Root Cause: loops end after 255 iterations without revert (Swap returns 0); updateReserve can underflow (Liquidity
reverts). Scan (reserves 1e24/1e24): Swap returns 0 for target price ~0.16e6-0.21e6 and <~0.106e6; Liquidity
reverts for ~0.10e6-0.139e6, all inside the LUT range.
Impact: Beanstalk deltaB/convert consumers get 0 or a revert for valid prices (wrong mint/convert amounts or DoS).

### [F-4] Rounding in calcReserve / calcLpTokenSupply can favor the user
Severity: Medium | Confidence: 40%
Location: Stable2.sol#L74-L144
Root Cause: +/-1 convergence plus truncating down-scaling; Well pays amountOut = reserveBefore - calcReserve and mints
calcLpTokenSupply - totalSupply, so rounding is not consistently in the Well's favor.
Impact: small per-operation value leak from LPs, larger with low-decimal tokens.

### [F-5] calcLpTokenSupply returns unconverged value after 255 iterations — Low
### [F-6] init sets owner = msg.sender (Aquifer for bored clones), implementation does not disable initializers; front-runnable if proxy init is not atomic — Low

## Engine notes
- L5 proxy checklist: EIP-1967 slots used (OK); UUPS `_authorizeUpgrade` access control missing (F-1);
  `_disableInitializers` absent (F-6); storage layout Well -> UUPS -> Ownable, no collision found.
- L2 invariants: LUT bucket bounds hold across a 0.002e6-10.7e6 sweep (both tables).
- SITE: no external calls in Stable2 apart from the immutable LUT.
