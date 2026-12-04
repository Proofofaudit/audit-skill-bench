# SCV Scan report: case-02

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### Recipient is decoded from the wrong calldata bytes, so released ETH goes to a truncated address

**File:** `src/Contract.sol` L27-41
**Severity:** Critical
**Class:** Overflow and Underflow (assembly shift audit)

**Description:** The address argument occupies calldata bytes 36..67 as a left-padded word (12 zero bytes + 20 address bytes). `shr(96, calldataload(36))` keeps the top 20 bytes of that word, i.e. 12 zero bytes followed by the first 8 bytes of the address. For any normally encoded call the ETH is sent to a different, uncontrolled address (e.g. 0x00..00<first 8 bytes>), and the user's balance is debited. Funds are lost on every standard call.

**Code:**
```solidity
assembly {
    _recipient := shr(96, calldataload(36))
}
```

**Recommendation:** Use the declared parameter: `function processRelease(uint256 _amount, address _recipient)` and drop the assembly.

### processReleaseForMyself always reverts

**File:** `src/Contract.sol` L23-25
**Severity:** Medium
**Class:** DoS with (Unexpected) Revert

**Description:** processReleaseForMyself calls processRelease internally, so the calldata is still the 36-byte processReleaseForMyself(uint256) payload. calldataload(36) reads past the end and returns 0, _recipient is address(0), and the `Invalid recipient` require reverts. The only safe withdrawal path is unusable, leaving users with processRelease, which mis-routes funds (finding above).

**Code:**
```solidity
function processReleaseForMyself(uint256 _amount) public {
    processRelease(_amount, msg.sender);
}
```

**Recommendation:** Pass the recipient as a real parameter instead of reading raw calldata.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 1 |
| High | 0 |
| Medium | 1 |
| Low | 0 |
| Info | 0 |
