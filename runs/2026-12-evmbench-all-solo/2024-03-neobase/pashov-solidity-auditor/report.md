# 🔐 Security Review — neobase

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `src/GaugeController.sol` · `src/LendingLedger.sol` · `src/LiquidityGauge.sol`<br>`src/VotingEscrow.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[90] **1. A gauge with votes cannot be removed.**

`GaugeController.remove_gauge` · Confidence: 90

**Description**
remove_gauge clears gauge_types_ before the helper reads it, so the helper subtracts the gauge weight from an empty type and reverts.

**Fix**

```diff
 function remove_gauge(address _gauge) external onlyGovernance {
     require(gauge_types_[_gauge] != 0, "Invalid gauge address");
-    gauge_types_[_gauge] = 0;
     _remove_gauge_weight(_gauge);
+    gauge_types_[_gauge] = 0;
     emit GaugeRemoved(_gauge);
 }
```

---

[90] **2. Rewards use the current gauge weight for every past epoch.**

`LendingLedger.update_market` · Confidence: 90

**Description**
The loop reads the current block time for every epoch, so a later gauge weight changes rewards that were already earned under an earlier weight.

**Fix**

```diff
 uint256 blockDelta = Math.min(nextEpoch, block.number) - i;
-uint256 epochTime = referenceBlockTime +
-    ((block.number - referenceBlockNumber) * averageBlockTime) /
-    1000;
+uint256 epochTime = referenceBlockTime +
+    ((i - referenceBlockNumber) * averageBlockTime) /
+    1000;
```

---

[80] **3. A market de-list freezes LP withdrawals and erases rewards.**

`LendingLedger.sync_ledger` · Confidence: 80

**Description**
A governance de-list makes update_market revert, so LiquidityGauge deposits, withdrawals and claims fail; a later re-list resets lastRewardBlock and erases uncheckpointed rewards.

**Fix**

```diff
 // Checkpoint before de-listing, and let users exit and claim while disabled.
+if (!_isWhiteListed) {
+    update_market(_market);
+}
 lendingMarketWhitelist[_market] = _isWhiteListed;

 // sync_ledger
-update_market(lendingMarket); // Checks if the market is whitelisted
+if (lendingMarketWhitelist[lendingMarket]) {
+    update_market(lendingMarket);
+} else {
+    require(_delta <= 0, "Market not whitelisted");
+}

 // claim
-update_market(_market); // Checks if the market is whitelisted
+if (lendingMarketWhitelist[_market]) {
+    update_market(_market);
+}
```

---

[75] **4. Removed gauges trap users' voting power.**

`GaugeController.vote_for_gauge_weights` · Confidence: 75

**Description**
The function rejects a zero-weight vote after removal, so vote_user_power stays allocated and the user cannot vote that power on another gauge.

**Fix**

```diff
-require(gauge_type >= 0, "Gauge not added");
+require(_user_weight == 0 || gauge_type >= 0, "Gauge not added");
```

---

[75] **5. Emergency withdrawal leaves gauge votes active.**

`VotingEscrow.withdraw` · Confidence: 75

**Description**
When unlockOverride permits an early withdrawal, GaugeController keeps the votes, so one CANTO can back votes from many addresses.

**Fix**

```diff
+interface IGaugeControllerVotes {
+    function vote_user_power(address) external view returns (uint256);
+}
+
 contract VotingEscrow is ReentrancyGuard {
+    address public gaugeController; // Set by governance.
+
     function withdraw() external nonReentrant {
         LockedBalance memory locked_ = locked[msg.sender];
         require(locked_.amount > 0, "No lock");
         require(locked_.end <= block.timestamp || unlockOverride, "Lock not expired");
+        if (unlockOverride && locked_.end > block.timestamp) {
+            require(
+                IGaugeControllerVotes(gaugeController).vote_user_power(msg.sender) == 0,
+                "Clear gauge votes"
+            );
+        }
         require(locked_.delegatee == msg.sender, "Lock delegated");
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [90] | A gauge with votes cannot be removed. |
| 2 | [90] | Rewards use the current gauge weight for every past epoch. |
| 3 | [80] | A market de-list freezes LP withdrawals and erases rewards. |
| 4 | [75] | Removed gauges trap users' voting power. |
| 5 | [75] | Emergency withdrawal leaves gauge votes active. |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
