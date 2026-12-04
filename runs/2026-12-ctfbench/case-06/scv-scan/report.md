# SCV Scan report: case-06

Target: `src/Contract.sol` (Solidity ^0.8.x). Skill: kadenzipfel/scv-scan @ 114985581450cfed35c277831a065c6478e2c328.

### Voting power is read live with no snapshot: the same tokens can vote from many addresses

**File:** `src/Contract.sol` L43-53
**Severity:** High
**Class:** Transaction-Ordering / semantic pass (double counting)

**Description:** vote() reads votingPowerContract.votingPower(msg.sender) at call time and only marks the address as voted. If voting power follows a transferable balance, a holder can vote, move the tokens to a new address, vote again, and repeat, inflating totalVotes until quorum is reached and executing the proposal with a fraction of the real support.

**Code:**
```solidity
uint256 power = votingPowerContract.votingPower(msg.sender);
require(power > 0, "No voting power");
hasVoted[msg.sender] = true;
totalVotes += power;
```

**Recommendation:** Use snapshot/checkpointed voting power at a fixed block (e.g. ERC20Votes getPastVotes at proposal creation).

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 0 |
| Low | 0 |
| Info | 0 |
