# scv-scan report — 2024-05-loop

- **Scope:** `src/PrelaunchPoints.sol`
- **Skill commit:** `114985581450cfed35c277831a065c6478e2c328`
- **Configured model:** `amazon-ergo`
- **Attempt:** 1

## Unaccounted ETH can be captured by an LRT claimer

**File:** `src/PrelaunchPoints.sol` L259-L263 (also affects the `receive()` path at L388)
**Severity:** Medium

**Description:** The non-ETH branch of `_claim` sets `claimedAmount` to the contract's entire ETH balance rather than to the ETH actually received from the user's swap. Any ETH that is otherwise unaccounted for after conversion—such as ETH sent directly to the contract or force-sent with `selfdestruct`—is therefore converted into lpETH for the next LRT claimer. Because a zero-percent LRT claim leaves the caller's LRT balance unchanged, an LRT holder can take that ETH without selling any tokens. This contradicts the `receive()` comment that directly sent ETH is locked forever.

**Code:**
```solidity
function _claim(address _token, address _receiver, uint8 _percentage, Exchange _exchange, bytes calldata _data)
    internal
    returns (uint256 claimedAmount)
{
    // ...
    } else {
        uint256 userClaim = userStake * _percentage / 100;
        _validateData(_token, userClaim, _exchange, _data);
        balances[msg.sender][_token] = userStake - userClaim;

        _fillQuote(IERC20(_token), userClaim, _data);

        // Uses all ETH held by the contract, not just this swap's proceeds.
        claimedAmount = address(this).balance;
        lpETH.deposit{value: claimedAmount}(_receiver);
    }
}
```

**Recommendation:** Account for swap proceeds explicitly. `_fillQuote` already measures the ETH balance delta; return that value and use it for the lpETH deposit instead of `address(this).balance`. Add explicit accounting and a recovery policy for ETH sent directly to the contract, and consider rejecting zero-percent claims. Do not treat unrelated ETH held by the contract as belonging to the current claim.

**PoC/test status:** Confirmed with `ScvScanDirectEth.t.sol::testDirectEthCanBeClaimedByLrtStaker`. After conversion, 5 ETH is sent directly to the contract. An LRT holder with a 10 LRT locked balance calls `claim` at 0% through a local no-op exchange; the caller receives 5 lpETH, the contract's ETH balance becomes zero, and the caller's 10 LRT claim balance remains unchanged. The test passed under Foundry with Solidity 0.8.20. The PoC artifact is retained in this entry's work directory; the temporary source-tree test was removed after the run.

## Validation notes

All four scv-scan phases were run inline: the cheatsheet was loaded first, the syntactic and semantic sweeps were completed, and candidate classes were checked against their full reference files only during validation. Candidates involving reentrancy, unchecked/overflow arithmetic, loop gas limits, timestamp dependence, low-level call return values and return data, access control, token standards, precision, requirement boundaries, and off-by-one behavior were discarded where the code's state ordering, checks, trusted integration assumptions, or time horizons made them non-exploitable.

`forge build` completed successfully. The local test run finished with 52 passing and 2 failing tests out of 54. The two failures were existing invariant tests under `test/ultrafuzz`; the 47 unit tests, core fuzz invariants, three other local tests, and the scv-scan PoC passed. The failures are test-suite signals for the ETH-accounting issue above, not a substitute for the independent PoC.

## Summary

| Severity | Count |
|----------|-------|
| Critical | 0     |
| High     | 0     |
| Medium   | 1     |
| Low      | 0     |
| Informational | 0 |
