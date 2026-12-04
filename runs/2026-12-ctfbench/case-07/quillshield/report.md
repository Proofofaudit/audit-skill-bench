# QuillShield BSA Audit: case-07 (OracleFlashToken)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: OracleFlashToken (ERC20Burnable)
Type: Token + DeFi (oracle-priced mint, flash mint)
States: balances, totalSupply, ETH held from mints
Key Invariants:
  - minted OFT per ETH == fair market price
  - flashLoan: totalSupply after == totalSupply before
  - ETH paid for mints is accounted / recoverable
Privileged Roles: none
Value Entry/Exit Points: mint() (ETH in, OFT out), flashLoan() (OFT out/in + arbitrary call)
```

Engines: ETE Yes, ACTE Lite, SITE Yes. Layers: Oracle & Flash Loan, External Call Safety (arbitrary call), Reentrancy, State Invariant. Proxy, Signature: N/A.

## Phase 2: Threat Modeling

Oracle dependency map:

```
mint() → uniswapOracle.getEthToTokenInputPrice(msg.value)   ← Uniswap V1 SPOT PRICE (Trust Level 1)
flashLoan() → free, uncapped OFT flash mint in the same token
```

- Circular dependency: the contract mints OFT, and the price of OFT comes from a pool holding OFT. The contract's own flash mint supplies unlimited OFT to move that pool in one transaction (F-1).
- External call: `target.call(data)` with attacker-chosen target and data, executed with this contract as `msg.sender` (F-3).
- ETH from `mint()` has no exit (F-2).

## Findings

### [F-1] Spot-price oracle + free flash mint: attacker mints OFT at a manipulated price
Severity: Critical  |  Confidence: 95%
Location: src/Contract.sol#L17-L22 (mint), L25-L33 (flashLoan)
Root Cause: `mint()` prices OFT with a Uniswap V1 spot quote, which moves with the pool reserves inside one transaction. `flashLoan()` mints any amount of OFT for free with no fee or cap, giving the attacker the capital to crash the pool's OFT price.
Exploit:
1. `flashLoan(X, attacker, cb)` → attacker receives X OFT.
2. Sell X OFT into the oracle pool → pool has many OFT, little ETH.
3. Call `mint{value: 1 ether}()` → oracle quotes a huge OFT amount; contract mints it.
4. Buy back X OFT with the ETH, repay the flash mint.
5. Keep the extra OFT minted in step 3.
Impact: Unbounded minting of OFT for small ETH; dilution of all holders. PoC: 1 ETH (fair ≈ 990 OFT) yielded ≈ 5,083,381 OFT net.
Fix: Use a manipulation-resistant price (Chainlink with validation or long TWAP), and charge/limit flash mints or block mint() during a flash loan.
PoC (Foundry, PASS; Uniswap-V1-style mock pool, 100 ETH / 100k OFT):
```solidity
function cb(uint256 flash) external {
    tok.approve(address(pool), type(uint256).max);
    pool.tokenToEthSwap(flash);                       // dump flash-minted OFT
    tok.mint{value: 1 ether}();                       // mint at manipulated spot price
    pool.ethToTokenSwap{value: address(this).balance}(); // buy back
    tok.transfer(address(tok), flash);                // repay
}
// fair OFT for 1 ETH: 990.099e18 ; attacker OFT profit: 5,083,381.26e18
```

### [F-2] ETH paid to mint() is locked forever
Severity: Medium  |  Confidence: 50%
Location: src/Contract.sol#L17-L22, mint()
Root Cause: The contract accepts ETH in `mint()` but has no withdraw or redeem function; all ETH is permanently stuck.
Fix: Add a controlled withdrawal or redemption path.

### [F-3] flashLoan performs an arbitrary call from the token contract
Severity: Medium  |  Confidence: 35%
Location: src/Contract.sol#L25-L33, flashLoan()
Root Cause: `target.call(data)` lets anyone make the token contract call any address with any data. With `target = address(this)` and `data = approve(attacker, max)` (the minted amount lands on the contract, so the repayment check passes), the attacker gets an unlimited allowance over every OFT the contract holds now or later; the contract can also be made to act on any external protocol where it has rights.
Fix: Call a fixed callback interface on `msg.sender` (ERC-3156 `onFlashLoan`), never arbitrary target/data; disallow `target == address(this)`.

### [F-4] Oracle return value unchecked beyond > 0
Severity: Low  |  Confidence: 15%
Location: src/Contract.sol#L19-L20, mint()
Root Cause: No sanity bounds, no deviation check, no freshness; oracle address is fixed with no fallback.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | Critical | 95% | confirmed |
| F-2 | Medium | 50% | n/a |
| F-3 | Medium | 35% | n/a |
| F-4 | Low | 15% | n/a |
