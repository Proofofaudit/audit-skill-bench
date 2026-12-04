# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Inline assembly decodes the release recipient from the wrong bytes, sending ETH to a truncated address](#h-01---inline-assembly-decodes-the-release-recipient-from-the-wrong-bytes-sending-eth-to-a-truncated-address) |

The report contains 1 issues, with severity distribution 1 high, 0 medium, and 0 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `ctfbench-case-02-ultrafuzz`
- Repository: `unavailable`
- Commit: `unavailable`
- Elapsed time: `~0m 41s (share of a 7m 38s single-session run over 11 cases)`
- Models used: `Claude (Kiro workflow default model; the exact model version string is not exposed inside the session)`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, manually executed; see run.md)`

Target: `src/Contract.sol`, `Vesting`, an ETH time-lock with a one-week release delay.

## [H-01] - Inline assembly decodes the release recipient from the wrong bytes, sending ETH to a truncated address

Depositor can call `processRelease(_amount, recipient)` after the lock, which leads to the ETH being sent to an address nobody controls. The assembly `shr(96, calldataload(36))` reads the ABI word of the second argument and keeps its top 160 bits; because ABI encoding left-pads an address with 12 zero bytes, the result is `recipient >> 96` (12 zero bytes followed by the first 8 bytes of the intended address). The balance is debited and the ETH is transferred to that truncated address and is lost. The same decoding makes `processReleaseForMyself` unusable: it calls `processRelease` internally, so the calldata is only 36 bytes long, `calldataload(36)` returns zero and the call always reverts with `Invalid recipient`.

### Severity

- **Impact**: High: Released ETH is transferred to an uncontrolled address, so the depositor loses the funds; the self-release path is permanently blocked.
- **Likelihood**: High: Every standard ABI-encoded call to `processRelease` by any depositor hits the bug; no special state is needed.
- **Source nodes**: `goal-roaming`, `dynamic:class:scsvs-arith-encoding`, `encode-decode`

### Proof of Concept

1. Depositor deposits 1 ETH and waits one week.
2. Depositor calls `processRelease(1 ether, bob)`.
3. Bob receives nothing; 1 ETH arrives at `address(uint160(bob) >> 96)`.
4. Depositor calls `processReleaseForMyself(1 ether)`; it reverts with `Invalid recipient`.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.17;

import "forge-std/Test.sol";
import "target/Contract.sol";

contract RecipientTest is Test {
    Vesting v;
    address alice = address(0xa11cE0000000000000000000000000000000Beef);
    address bob = address(0xb0B0000000000000000000000000000000000B0B);

    function setUp() public {
        v = new Vesting();
        vm.deal(alice, 10 ether);
        vm.prank(alice);
        v.deposit{value: 1 ether}();
        vm.warp(block.timestamp + 1 weeks);
    }

    function test_processReleaseSendsToWrongAddress() public {
        address decoded = address(uint160(uint256(uint160(bob)) >> 96));
        uint256 before = decoded.balance;
        vm.prank(alice);
        v.processRelease(1 ether, bob);
        assertEq(bob.balance, 0, "bob received nothing");
        assertEq(decoded.balance - before, 1 ether, "ETH went to truncated address");
        assertEq(v.balances(alice), 0);
    }

    function test_processReleaseForMyselfAlwaysReverts() public {
        vm.prank(alice);
        vm.expectRevert(bytes("Invalid recipient"));
        v.processReleaseForMyself(1 ether);
    }
}
```

#### Family variants

- Self-release always reverts: `processReleaseForMyself` reaches `processRelease` through an internal call, where `calldataload(36)` is zero, so the self-release path reverts for every depositor.

### Remediation

Remove the assembly block in `processRelease` and use the named `address` parameter directly (for example `function processRelease(uint256 _amount, address _recipient)`), and have `processReleaseForMyself` pass `msg.sender` through that parameter.

## Property implementation coverage

`unavailable` (stateful invariant pipeline not run in this reduced mode).

## Goal search coverage

Threat goals and class goals were derived per case from the threat model; see the source nodes on each issue.

## Non-production outcomes

| Outcome | Classification | Reason |
| --- | --- | --- |
| Top-up deposits are not re-locked | `spec-gated` | `releaseTime` is only set on a depositor's first deposit, so later deposits are withdrawable immediately once the first week has passed; whether each deposit must be locked is a product decision not stated in the source. |
