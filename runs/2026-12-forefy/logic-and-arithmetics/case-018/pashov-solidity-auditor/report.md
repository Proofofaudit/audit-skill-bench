# 🔐 Security Review — logic-and-arithmetics-case-018

---

## Scope

|  |  |
| --- | --- |
| **Mode** | default |
| **Files reviewed** | `./src/VestingFactory.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[75] **1. createSchedule makes a schedule with no token, so claims pay nothing**

`VestingFactory.createSchedule` · Confidence: 75

**Description**
A schedule from createSchedule has token address(0), so no tokens are pulled, and claim marks the amount claimed and emits Claimed with no transfer to the beneficiary.

**Fix**

```diff
-        return _createSchedule(beneficiary, address(0), total, start, cliff, duration);
+        revert InvalidSchedule(); // or take a token parameter
@@ _createSchedule
-        if (token != address(0)) {
-            if (!IERC20(token).transferFrom(msg.sender, address(this), total)) revert TransferFailed();
-        }
+        if (token == address(0)) revert InvalidSchedule();
+        if (!IERC20(token).transferFrom(msg.sender, address(this), total)) revert TransferFailed();
```

---

Findings List

| # | Confidence | Title |
|---|---|---|
| 1 | [75] | createSchedule makes a schedule with no token, so claims pay nothing |

---

## Leads

_Vulnerability trails with concrete code smells where the full exploit path could not be completed in one analysis pass. These are not false positives — they are high-signal leads for manual review. Not scored._

- **_createSchedule accepts any start time** — `VestingFactory._createSchedule` — Code smells: start may be far in the past, so the schedule vests in full at once; cliff may equal duration; transferAdmin accepts address(0) — An admin input error vests a full grant at once or locks the factory. It needs an admin action.
- **totalClaimable leaves out terminated schedules that still have a balance** — `VestingFactory.totalClaimable` — Code smells: terminated schedules keep terminatedVested - claimed claimable, but the loop skips them — A beneficiary or a front end reads a smaller claimable total than claim pays. No fund loss is proven.

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended. For a consultation regarding your projects' security, visit [https://www.pashov.com](https://www.pashov.com)
