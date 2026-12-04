# sc-auditor (security-auditor v2.0.0) report: case-07

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: mint() prices with a manipulable Uniswap spot quote

- Severity: HIGH | Confidence: Likely | Category: oracle_randomness | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 17-22 (mint)
- DA chain: attack=sustained (1), verify=sustained (0); No conflict (sustained/sustained); standard matrix -> verified

`mint` uses `getEthToTokenInputPrice(msg.value)`, a spot quote from pool reserves. An attacker skews the pool (e.g. with a flash loan) to make the quote large, mints far more tokens than the ETH is worth, then restores the pool.

**Exploit sketch**: skew pool -> mint{value:1 ether} -> unskew

**Numeric example**: >50x tokens for 1 ETH

**Impact**: Unbacked token inflation.

**Remediation**: Use a manipulation-resistant oracle.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

### HS-002: flashLoan makes an arbitrary call from the token contract (target and data user-chosen)

- Severity: HIGH | Confidence: Likely | Category: access_control | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 25-33 (flashLoan)
- DA chain: attack=sustained (1), verify=sustained (1); No conflict (sustained/sustained); standard matrix -> verified

`flashLoan` executes `target.call(data)` with both values chosen by the caller, and the call comes from the token contract. With `target = address(this)` and `data = approve(attacker, max)`, the token contract approves the attacker over its own balance (amount 0 so repayment check passes). Any tokens held by the contract can then be taken, and any external approval/permission granted to the token address can be abused.

**Exploit sketch**: flashLoan(0, address(token), approve(attacker, max)) -> transferFrom(token, attacker, bal)

**Numeric example**: 10e18 held by contract stolen

**Impact**: Theft of tokens held by the contract; contract acts as arbitrary caller.

**Remediation**: Use an ERC-3156 style callback interface and disallow self-calls.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS003`

### HS-003: ETH paid to mint() is locked forever (no withdraw/burn-for-ETH)

- Severity: MEDIUM | Confidence: Likely | Category: accounting_entitlement | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 17-22 (mint)
- DA chain: attack=sustained (0), verify=sustained (0); No conflict (sustained/sustained); standard matrix -> verified

The contract accepts ETH in `mint` but has no function to withdraw or redeem it. All ETH is permanently locked (Slither locked-ether).

**Exploit sketch**: mint{value:1 ether}

**Numeric example**: 1 ETH locked

**Impact**: All mint proceeds lost.

**Remediation**: Add a redemption or withdrawal path.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### HS-004: Unlimited fee-free flash mint

- Severity: LOW | Confidence: Likely | Category: design_tradeoff | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 25-33 (flashLoan)
- DA chain: attack=sustained (-1), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

Any amount can be flash-minted for free, which amplifies attacks on integrations that read balances or totalSupply of this token.

**Exploit sketch**: flashLoan(1e30, borrower, cb)

**Numeric example**: 1e30 tokens in one tx

**Impact**: Amplifies other attacks.

**Remediation**: Cap flash amount or add a fee.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS004`

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 1, 'low': 1, 'informational': 2}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - locked-ether: 1 (likely real)
  - missing-zero-check: 1 (likely false positive)
  - low-level-calls: 1 (likely real)

## System Map Summary

- **OracleFlashToken** (src/Contract.sol): ERC20 minted for ETH at a Uniswap V1 spot quote; offers free flash mints with an arbitrary callback. Roles: none.

Key invariants:
- INV-001 (local): Minted tokens reflect fair ETH value
- INV-002 (local): ETH paid in is recoverable / backs supply
- INV-003 (local): Contract never acts on behalf of arbitrary callers

Hotspots (HUNT, merged and ranked):
- HS-002 [callback_liveness, critical] flashLoan makes an arbitrary call from the token contract (target and data user-chosen)
- HS-001 [token_oracle_statefulness, critical] mint() prices with a manipulable Uniswap spot quote
- HS-003 [economic_differential, medium] ETH paid to mint() is locked forever (no withdraw/burn-for-ETH)
- HS-004 [economic_differential, low] Unlimited fee-free flash mint
