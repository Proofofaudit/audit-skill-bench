# QuillShield BSA Audit: case-02 (Vesting, ETH)

Skill: quillai-network/quillshield_skills @ 0cd0057d3b6b0e50e4a0e04807773d7fae0f1aaf. Methodology: Behavioral State Analysis + selected layers.

## Phase 1: Behavioral Decomposition

```
Contract: Vesting
Type: DeFi (ETH time-lock vault)
States: balances[user], releaseTime[user]
Key Invariants:
  - address(this).balance >= Σ balances
  - a user can only withdraw own balance, after releaseTime
  - released ETH reaches the chosen recipient
Privileged Roles: none
Value Entry/Exit Points: deposit() (in), processRelease() (out via call)
```

Engines: ETE Yes, ACTE Yes, SITE Yes. Layers: Input & Arithmetic (calldata parsing), External Call, Reentrancy, DoS (timestamp), Semantic Guard. Oracle, Proxy, Signature: N/A.

## Phase 2: Threat Modeling

- ETE: value exits only in `processRelease`; the exit address is computed with inline assembly, not from the ABI-decoded argument (F-1).
- ACTE: no privileged functions; `processRelease` debits `msg.sender` only. No escalation.
- SITE / Reentrancy: balance debited before `call` (CEI respected). No reentrancy.
- Semantic Guard: `releaseTime` written only on first deposit, so later deposits skip the lock (F-3).

## Findings

### [F-1] processRelease sends ETH to a truncated address (wrong calldata decoding)
Severity: High  |  Confidence: 99%
Location: src/Contract.sol#L27-L41, processRelease()
Root Cause: `_recipient := shr(96, calldataload(36))` reads the 32-byte ABI word of the address argument and shifts right by 96 bits. ABI addresses are right-aligned, so this keeps the 12 zero padding bytes plus the first 8 bytes of the address and drops the rest. The resulting address (`0x000000000000000000000000<8 bytes>`) has no known key. The declared `address` parameter is never used.
Exploit:
1. User deposits, waits one week.
2. Calls `processRelease(x, recipient)`.
3. `balances[user] -= x`; ETH goes to `address(uint160(recipient) >> 96)` and is lost.
Impact: Every release through this function burns the released ETH; all deposited ETH is effectively unrecoverable.
Fix: Use the named argument: `function processRelease(uint256 _amount, address _recipient)`; drop the assembly (or use `calldataload(36)` without the shift, masked to 160 bits).
PoC (Foundry, PASS):
```solidity
function test_releaseSendsToWrongAddress() public {
    address recipient = makeAddr("bob");
    vm.prank(alice);
    v.processRelease(1 ether, recipient);
    assertEq(recipient.balance, 0);
    address actual = address(uint160(uint256(uint160(recipient)) >> 96));
    assertEq(actual.balance, 1 ether);
    assertEq(v.balances(alice), 9 ether);
}
```

### [F-2] processReleaseForMyself always reverts (internal call reads calldata past its end)
Severity: High  |  Confidence: 95%
Location: src/Contract.sol#L23-L25 and L29-L33, processReleaseForMyself() / processRelease()
Root Cause: When called internally, `processRelease` still reads `calldataload(36)` from the outer call's calldata. `processReleaseForMyself(uint256)` calldata is only 36 bytes, so the load returns 0 and `require(_recipient != address(0))` reverts.
Exploit:
1. User calls `processReleaseForMyself(x)` after the lock.
2. Always reverts with "Invalid recipient".
Impact: The self-withdraw path is unusable; combined with F-1, there is no working way to get ETH out, so all deposits are locked or lost.
Fix: Pass `msg.sender` through a normal parameter instead of reading raw calldata.
PoC (Foundry, PASS):
```solidity
function test_releaseForMyselfAlwaysReverts() public {
    vm.prank(alice);
    vm.expectRevert(bytes("Invalid recipient"));
    v.processReleaseForMyself(1 ether);
}
```

### [F-3] Lock applies only to the first deposit
Severity: Low  |  Confidence: 20%
Location: src/Contract.sol#L14-L21, deposit()
Root Cause: `releaseTime` is set only when zero; later deposits are immediately releasable once the first week has passed.

### [F-4] Redundant balance check
Severity: Low (Info)  |  Confidence: 10%
Location: src/Contract.sol#L35-L36, processRelease()
Root Cause: Lines 35 and 36 check the same condition.

## Score Summary

| ID | Severity | Confidence | PoC |
|---|---|---|---|
| F-1 | High | 99% | confirmed |
| F-2 | High | 95% | confirmed |
| F-3 | Low | 20% | n/a |
| F-4 | Low | 10% | n/a |
