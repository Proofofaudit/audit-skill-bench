# sc-auditor (security-auditor v2.0.0) report: case-03

Target: `src/Contract.sol`. Mode: `default`, autonomous gates, serial fallback. HUNT selection: all.

## 1. Proved Findings

### HS-001: Unbounded push loop in distribute(): single revert or gas limit locks the whole airdrop

- Severity: HIGH | Confidence: Likely | Category: callback_liveness | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 36-50 (distribute)
- DA chain: attack=sustained (0), verify=sustained (0); No conflict (sustained/sustained); standard matrix -> verified

`distribute` transfers to every participant in one loop and requires each transfer to succeed. A participant that cannot receive (blacklisted or reverting token hook) or a participant list large enough to exceed the block gas limit makes `distribute` revert every time. `distributed` is never set and the tokens stay locked, with no alternative path.

**Exploit sketch**: register N addresses before deadline -> after deadline distribute() reverts

**Numeric example**: 3001 participants -> 88,065,099 gas for distribute (> 30M block limit); a single blacklisted recipient reverts the loop

**Impact**: All airdrop tokens permanently locked.

**Remediation**: Use a pull pattern (`claim()` per participant) or batched distribution with skip on failure.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS001`

### HS-002: Non-standard ERC-20 (no bool return) makes distribute() always revert

- Severity: MEDIUM | Confidence: Likely | Category: token_integration | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 42-49 (distribute)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

`distribute` uses `require(token.transfer(...))` through the IERC20 interface. Tokens such as USDT return no value, so ABI decoding fails and every call reverts, locking the tokens.

**Exploit sketch**: distribute()

**Numeric example**: USDT-like token: every distribute reverts

**Impact**: Airdrop unusable and funds locked for such tokens.

**Remediation**: Use SafeERC20.safeTransfer.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS002`

### HS-003: Rounding remainder and late-arriving tokens are locked forever

- Severity: LOW | Confidence: Likely | Category: math_rounding | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 42-45 (distribute)
- DA chain: attack=sustained (0), verify=sustained (-1); No conflict (sustained/sustained); standard matrix -> verified

`amountPerParticipant` rounds down, and `distributed` is a one-shot flag with no sweep. The remainder and any tokens sent after distribution are permanently stuck.

**Exploit sketch**: distribute() -> send more tokens

**Numeric example**: 100 / 2... with 3 participants -> 1 stuck

**Impact**: Small permanent loss.

**Remediation**: Add a sweep or give the remainder to the last recipient.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS003`

## 2. Confirmed (Unproven)

None.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

### HS-004: Constructor auto-registers the deployer

- Severity: INFORMATIONAL | Confidence: Possible | Category: design_tradeoff | Status: verified | Proof: foundry_poc
- Location: src/Contract.sol lines 20-25 (constructor)
- DA chain: attack=degraded (-4), verify=degraded (-4); No conflict (degraded/degraded); standard matrix -> verified

The constructor calls `register()`, so the deployer becomes a participant (and deployment reverts if the deployer is not eligible).

**Exploit sketch**: deploy

**Numeric example**: deployer takes 1/N

**Impact**: Deployer takes a share.

**Remediation**: Document or remove.

**Witness**: `.sc-auditor-work/pocs/Exploit.t.sol::test_exploit_HS004`

## 5. Discarded

None.

## Static Analysis Summary

- Slither: available; counts {'critical': 0, 'high': 0, 'medium': 0, 'low': 3, 'informational': 0}
- Aderyn: aderyn not installed (TOOL_NOT_FOUND)
- Checklist: Cyfrin audit-checklist loaded (370 items)
  - calls-loop: 1 (likely real)
  - timestamp: 2 (likely false positive)

## System Map Summary

- **Airdrop** (src/Contract.sol): Eligible users register before a deadline; after it, the whole token balance is split equally and pushed to every participant in one loop. Roles: none.

Key invariants:
- INV-001 (system): After the deadline, the token balance can always be distributed to participants (liveness)
- INV-002 (local): All tokens held are distributed; none remain stuck

Hotspots (HUNT, merged and ranked):
- HS-001 [callback_liveness, high] distribute() pushes to every participant in one unbounded loop: one reverting transfer or gas limit blocks all
- HS-002 [token_oracle_statefulness, medium] require(token.transfer(...)) breaks for tokens that return no bool (USDT-style)
- HS-004 [semantic_consistency, low] Constructor calls register(): deployer is auto-registered as a participant
- HS-003 [economic_differential, low] Rounding dust and tokens arriving after distribute() are stuck forever
