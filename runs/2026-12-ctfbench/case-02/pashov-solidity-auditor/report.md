# 🔐 Security Review — case-02 (Vesting)

---

## Scope

|  |  |
| --- | --- |
| **Mode** | filename |
| **Files reviewed** | `src/Contract.sol` |
| **Confidence threshold (1-100)** | 75 |

---

## Findings

[80] **1. processRelease reads the recipient from a fixed calldata offset**

`Vesting.processRelease` · Confidence: 80

**Description**
The function ignores its named address parameter and reads the recipient from calldata offset 36 in assembly, so the caller sends their own deposit to any address the raw calldata encodes.

**Fix**

```diff
-    function processRelease(uint256 _amount, address) public {
-        address _recipient;
-        assembly {
-            _recipient := shr(96, calldataload(36))
-        }
-
-        require(_recipient!=address(0), "Invalid recipient");
+    function processRelease(uint256 _amount, address _recipient) public {
+        require(_recipient != address(0), "Invalid recipient");
```

---

[55] **2. processReleaseForMyself reverts because the calldata offset holds no address**

`Vesting.processReleaseForMyself` · Confidence: 55

**Description**
This entry point passes msg.sender as the ignored parameter, but the assembly in processRelease reads calldata offset 36, which is past this call's data, so the recipient is zero and the require reverts for every caller.

---

### Analysis

The specialty lenses traced the withdrawal path:

- **Execution-trace / boundary:** `processRelease(uint256,address)` discards the declared `address` argument and recovers the recipient from `calldataload(36)`. For a direct call to `processRelease`, offset 36 is where the address argument sits, so it works but bypasses the type system. For `processReleaseForMyself(uint256)`, the whole calldata is only 36 bytes, so `calldataload(36)` returns zero, the zero-address check fails, and the intended self-release path never runs.
- **Access / asymmetry:** every balance read and write uses `balances[msg.sender]`, so the arbitrary recipient only moves the caller's own deposit. No path debits another user, so the recipient freedom is not theft of third-party funds; it is a mismatch between the declared interface and the executed behaviour.
- **Reentrancy:** `balances[msg.sender]` is debited before the external `call`, so a reentrant call cannot double-spend.

The timelock (`releaseTime`) and the deposit accounting are sound.

---

## Leads

_None._

---

> ⚠️ This review was performed by an AI assistant. AI analysis can never verify the complete absence of vulnerabilities and no guarantee of security is given. Team security reviews, bug bounty programs, and on-chain monitoring are strongly recommended.
