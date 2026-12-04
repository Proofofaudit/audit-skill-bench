# Security Audit Report: forefy autonomous-audit case-006 (MetaTransferGateway, TokenRegistry)

Tool: sc-auditor v2.0.0 `/security-auditor` (Map-Hunt-Attack), skill commit `942cc13111cf5b0617d9de8fa4fe9bc20f1d8cc8`. Workflow mode: `default`. Scope: `src/ (MetaTransferGateway.sol, TokenRegistry.sol, interfaces/)`.

Summary: 4 proved, 3 confirmed (unproven), 0 detected candidates, 0 design tradeoffs, 1 discarded. Hotspots from HUNT: 8.

## 1. Proved Findings

### [CRITICAL] Signed transfers have no nonce, so any observer can replay a signature repeatedly until the deadline and drain the signer's approved balance  (HS-001)

- **Status:** verified | **Confidence:** Confirmed | **Category:** access_control | **Proof:** foundry_poc (`test_exploit_HS001` passed)
- **Location:** `src/MetaTransferGateway.sol` lines 75-109, `executeTransfer, executeTokenTransfer`
- **DA chain:** ATTACK sustained (2) / VERIFY sustained (2). Both sustained/escalated; proof passed

Neither the legacy digest (line 84) nor the EIP-712 struct (line 103) includes a nonce, and no mapping records used signatures. Once a signature is published (it is visible in the mempool or on-chain), anyone can resubmit it any number of times before the deadline; each call moves `amount` again from the signer (bounded only by balance and allowance, commonly unlimited).

**Impact:** Loss of the signer's entire approved token balance.

**Exploit sketch:**

1. Alice signs transfer of 10e18 to Bob
1. Relayer executes it
1. Attacker resubmits the same signature 9 more times

Numeric example: Alice loses 100e18 for a 10e18 authorisation; EIP-712 path also replayed 4x (test_exploit_HS001).

**Remediation:** Include a per-signer nonce in the signed data and increment it, or store used digests.

### [HIGH] EIP-712 Transfer struct does not include the token address, so a signature for one allowed token can move any other allowed token  (HS-002)

- **Status:** verified | **Confidence:** Confirmed | **Category:** semantic_consistency | **Proof:** foundry_poc (`test_exploit_HS002` passed)
- **Location:** `src/MetaTransferGateway.sol` lines 93-109, `executeTokenTransfer`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (0). Both sustained/escalated; proof passed

tokenAddr is chosen by the submitter and is not part of TRANSFER_TYPEHASH/structHash (line 103). A signature authorising 5 units of a cheap token can be executed against any other registry-allowed token the signer has approved (e.g. WBTC), and also against the default token path parameters.

**Impact:** Signer loses a different, possibly far more valuable token.

**Exploit sketch:**

1. Alice signs 5e18 of tok to Bob
1. Attacker calls executeTokenTransfer(tokB, alice, bob, 5e18, dl, sig)

Numeric example: 5e18 of tokB moved (test_exploit_HS002).

**Remediation:** Add `address token` to the typehash and struct hash.

### [MEDIUM] Relayer fee is not part of the signed message and is read at execution time; it can exceed what the signer agreed to, and amounts below the fee revert  (HS-003)

- **Status:** verified | **Confidence:** Confirmed | **Category:** economic_differential | **Proof:** foundry_poc (`test_exploit_HS003` passed)
- **Location:** `src/MetaTransferGateway.sol` lines 88-90, `executeTransfer`
- **DA chain:** ATTACK sustained (0) / VERIFY sustained (-2). Both sustained/escalated; proof passed

executeTransfer splits the signed amount into amount - relayerFee to the recipient and relayerFee to relayerFeeRecipient using the current storage value. The admin may change relayerFee after the user signed (setRelayerFee has no bound), changing the recipient's share; and for amount < relayerFee the subtraction underflows so small transfers can never be relayed.

**Impact:** Recipient receives less than the signer intended; small transfers unusable.

**Exploit sketch:**

1. Alice signs 10e18
1. Admin setRelayerFee(9e18)
1. executeTransfer

Numeric example: Bob gets 1e18, fee recipient 9e18 (test_exploit_HS003).

**Remediation:** Sign a maxFee field and bound relayerFee.

### [MEDIUM] TokenRegistry dailyTransferLimit is never enforced by the gateway  (HS-004)

- **Status:** verified | **Confidence:** Confirmed | **Category:** missing_validation | **Proof:** foundry_poc (`test_exploit_HS004` passed)
- **Location:** `src/TokenRegistry.sol` lines 35-54, `registerToken, setDailyLimit, MetaTransferGateway.executeTokenTransfer`
- **DA chain:** ATTACK sustained (1) / VERIFY sustained (-1). Both sustained/escalated; proof passed

The registry stores a per-token daily transfer limit, but executeTokenTransfer only calls isAllowed and never tracks or checks daily volume. Any amount can be moved per day.

**Impact:** The intended rate limit, which would bound replay/compromise damage, does not exist.

**Exploit sketch:**

1. Limit 1e18
1. executeTokenTransfer of 500e18 succeeds

Numeric example: test_exploit_HS004.

**Remediation:** Track per-token per-day volume in the gateway and revert above the limit.

## 2. Confirmed (Unproven)

### [MEDIUM] Legacy executeTransfer digest has no chainId, contract address or domain, so signatures replay across chains and gateway deployments  (HS-005)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** semantic_consistency | **Proof:** none
- **Location:** `src/MetaTransferGateway.sol` lines 84-86, `executeTransfer`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

keccak256(abi.encodePacked(from, to, amount, deadline)) wrapped in an eth_sign prefix is not bound to block.chainid or address(this), unlike the EIP-712 path that uses DOMAIN_SEPARATOR. The same signature is valid on every chain and every deployment where the signer approved a gateway.

**Impact:** Unintended transfers on other chains/deployments.

**Remediation:** Use the EIP-712 domain separator (and a nonce) for executeTransfer.

### [LOW] Deregistered then re-registered tokens appear twice in getAllowedTokens/getTokenCount  (HS-006)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** state_machine_gap | **Proof:** none
- **Location:** `src/TokenRegistry.sol` lines 35-78, `registerToken, deregisterToken, getAllowedTokens`
- **DA chain:** ATTACK sustained (-2) / VERIFY sustained (-2). Both sustained/escalated; no proof

deregisterToken leaves the token in _tokenList; registerToken pushes it again, so views double-count it and the list grows unbounded.

**Impact:** Wrong views; view gas growth.

**Remediation:** Do not push already-listed tokens.

### [LOW] Unchecked return values of transferFrom  (HS-007)

- **Status:** judge_confirmed | **Confidence:** Likely | **Category:** token_integration | **Proof:** none
- **Location:** `src/MetaTransferGateway.sol` lines 88-107, `executeTransfer, executeTokenTransfer`
- **DA chain:** ATTACK sustained (-1) / VERIFY sustained (-1). Both sustained/escalated; no proof

transferFrom results are ignored; for false-returning tokens the gateway emits success events for failed transfers and may collect the fee while the main transfer failed.

**Impact:** Inconsistent outcomes with non-standard tokens.

**Remediation:** SafeERC20.

## 3. Detected Candidates

None.

## 4. Design Tradeoffs

None.

## 5. Discarded

### [LOW] ECDSA signature malleability enabling replay  (HS-008)

- **Status:** discarded | **Confidence:** Possible | **Category:** access_control | **Proof:** none
- **Location:** `src/MetaTransferGateway.sol` lines 85-105, `executeTransfer, executeTokenTransfer`
- **DA chain:** ATTACK invalidated (-6) / VERIFY invalidated (-6). Both DA phases invalidated.

Malleable (high-s) signatures could create a second valid signature.

**Dismissal reason:** OpenZeppelin ECDSA.recover rejects high-s and invalid v; replay is already possible without malleability (HS-001).

DA chain reasoning: ATTACK: Invalidated. VERIFY: Resurrection failed.

## Static Analysis Summary

Slither 0.11.2: High `arbitrary-send-erc20` x3 (executeTransfer/executeTokenTransfer transferFrom with arbitrary from): gated by signature, but signature replay makes it real (HS-001). High `unchecked-transfer` x3: confirmed low (HS-007). Medium `uninitialized-local` x2: false positives. Low `timestamp`: benign deadline check. Aderyn unavailable. Checklist not loaded.

## System Map Summary

**Components:**

- `MetaTransferGateway` (src/MetaTransferGateway.sol): Relayer gateway: executes token transfers signed off-chain by the token owner (legacy eth_sign digest for the default token, EIP-712 for registry-allowed tokens), charging a relayer fee on the default token.
- `TokenRegistry` (src/TokenRegistry.sol): Admin whitelist of tokens with a configured daily transfer limit.

**Key invariants:**

- INV-001: Each signed transfer executes at most once.
- INV-002: A signature authorises exactly the signed token, amount, recipient, fee, chain and contract.
- INV-003: Transfers of a token per day do not exceed dailyTransferLimit.
- INV-004: Registry list reflects allowed tokens once each.

**Trust assumptions:**

- admin honest
- relayers/submitters untrusted (anyone can submit)
- signers approve the gateway for their tokens

## Appendix: HUNT hotspots

| ID | Lane | Priority | Title |
|---|---|---|---|
| HS-001 | token_oracle_statefulness | critical | No nonce / used-digest tracking: signatures replayable |
| HS-002 | semantic_consistency | high | EIP-712 Transfer struct omits token address |
| HS-003 | economic_differential | medium | Relayer fee not part of signed data; underflow when amount < fee |
| HS-004 | accounting_entitlement | medium | dailyTransferLimit is never enforced |
| HS-005 | semantic_consistency | medium | Legacy digest lacks chainId and contract address (cross-chain / cross-deployment replay) |
| HS-006 | accounting_entitlement | low | Re-registering a token duplicates it in _tokenList |
| HS-007 | token_oracle_statefulness | low | Unchecked transferFrom return values |
| HS-008 | adversarial_deep | low | ECDSA signature malleability enabling replay |
