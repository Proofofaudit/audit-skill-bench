# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Signed transfers have no nonce and can be replayed until the deadline](#h-01---signed-transfers-have-no-nonce-and-can-be-replayed-until-the-deadline) |
| H-02 | [[H-02] - executeTokenTransfer does not sign the token address, so a signature for one token moves any allowed token](#h-02---executetokentransfer-does-not-sign-the-token-address-so-a-signature-for-one-token-moves-any-allowed-token) |
| M-01 | [[M-01] - executeTransfer signs a raw packed hash with no chain id or contract address](#m-01---executetransfer-signs-a-raw-packed-hash-with-no-chain-id-or-contract-address) |
| M-02 | [[M-02] - TokenRegistry daily transfer limits are never enforced](#m-02---tokenregistry-daily-transfer-limits-are-never-enforced) |
| L-01 | [[L-01] - transferFrom return values are ignored](#l-01---transferfrom-return-values-are-ignored) |

The report contains 5 issues, with severity distribution 2 high, 2 medium, and 1 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-006`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 27s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - Signed transfers have no nonce and can be replayed until the deadline

Neither signed message includes a nonce and the contract records no used digests. Anyone who sees a valid signature (relayer, mempool observer, `to`) can submit it again and again until `deadline`, each time moving `amount` from `from` to `to` (plus the relayer fee in executeTransfer), until the signer's allowance or balance is exhausted.

### Severity

- **Impact**: High: The signer's approved balance can be drained by repeated execution.
- **Likelihood**: High: Signatures are public once submitted; replay needs no privilege.
- **Source nodes**: `dynamic:threat:signature:replay-no-nonce`
- **Location**: `MetaTransferGateway.sol` lines 75-109, `executeTransfer, executeTokenTransfer`

### Proof of Concept

1. Alice approves the gateway for 1000 tokens and signs a transfer of 10 to Bob with a one-day deadline.
2. Relayer submits it; Bob receives 10 - fee.
3. Bob resubmits the same calldata 99 more times and receives Alice's whole allowance.

### Remediation

Add a per-signer nonce to both signed structs and increment it on use (or mark digests used).

## [H-02] - executeTokenTransfer does not sign the token address, so a signature for one token moves any allowed token

The EIP-712 struct is `Transfer(from,to,amount,deadline)`; tokenAddr is a free parameter. A signature that authorizes moving 100 units of a cheap token can be executed with tokenAddr set to any other allowed token the signer has approved (for example a high-value token), transferring 100 units of it.

### Severity

- **Impact**: High: The signer loses tokens they never authorized to move.
- **Likelihood**: Medium: Requires the signer to have approved the gateway for more than one allowed token.
- **Source nodes**: `dynamic:threat:signature:token-not-signed`
- **Location**: `MetaTransferGateway.sol` lines 93-109, `executeTokenTransfer`

### Proof of Concept

1. Alice approves the gateway for USDC and WETH, both allowed.
2. Alice signs Transfer(alice, bob, 100e18, deadline) intending a token with 18 decimals worth little.
3. Bob calls executeTokenTransfer(WETH, alice, bob, 100e18, ...) and receives 100 WETH.

### Remediation

Add `address token` to the typehash and struct hash.

## [M-01] - executeTransfer signs a raw packed hash with no chain id or contract address

executeTransfer verifies `keccak256(abi.encodePacked(from, to, amount, deadline))` as an eth_sign message, ignoring the contract's own DOMAIN_SEPARATOR. The same signature is valid on every chain and on every deployment of this gateway (or any contract using the same scheme) where the signer has an allowance.

### Severity

- **Impact**: High: The signer's tokens can be moved on other chains or deployments without consent.
- **Likelihood**: Low: Requires the signer to have allowances on another deployment or chain.
- **Source nodes**: `dynamic:threat:signature:no-domain-binding`
- **Location**: `MetaTransferGateway.sol` lines 84-86, `executeTransfer`

### Proof of Concept

1. Alice signs a transfer for gateway A on chain 1.
2. The same calldata is submitted to gateway B (or on chain 2) where Alice has an allowance, and succeeds.

### Remediation

Use the EIP-712 domain separator (with nonce) for executeTransfer as well.

## [M-02] - TokenRegistry daily transfer limits are never enforced

TokenRegistry stores dailyTransferLimit per token and lets the admin update it, but MetaTransferGateway only checks isAllowed. No transfer volume is tracked, so the limit that is supposed to bound losses per day has no effect, including during replay of signatures.

### Severity

- **Impact**: Medium: A risk control the admin configures does not limit transfers.
- **Likelihood**: High: Always.
- **Source nodes**: `dynamic:threat:limits:daily-limit-unenforced`
- **Location**: `TokenRegistry.sol` lines 8, 35-54; MetaTransferGateway.sol 93-109, `registerToken, setDailyLimit, executeTokenTransfer`

### Proof of Concept

1. Admin registers a token with a daily limit of 100.
2. executeTokenTransfer moves 1000 in one call.

### Remediation

Track per-token daily volume in the gateway and revert above dailyTransferLimit.

## [L-01] - transferFrom return values are ignored

The gateway ignores the bool returned by transferFrom. For allowed tokens that return false, executions emit success events without moving tokens, and the relayer-fee leg can fail silently while the main leg succeeds.

### Severity

- **Impact**: Low: Wrong events and unpaid fees; no theft.
- **Likelihood**: Medium: Depends on allowed tokens.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `MetaTransferGateway.sol` lines 88-89, 107, `executeTransfer, executeTokenTransfer`

### Proof of Concept

1. An allowed token returns false on insufficient allowance.
2. executeTokenTransfer emits TokenTransferExecuted although nothing moved.

### Remediation

Use SafeERC20.safeTransferFrom.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| Admin can raise relayerFee after users sign, redirecting the transfer amount to the fee recipient | `false-positive` | Direct misuse of a trusted admin role; capped at Low by the severity rules and judged not a production bug by the 3-of-4 quorum. |

## Goal search coverage

- `dynamic:threat:signature:replay-no-nonce`: 1 finding (promoted)
- `dynamic:threat:signature:token-not-signed`: 1 finding (promoted)
- `dynamic:threat:signature:no-domain-binding`: 1 finding (promoted)
- `dynamic:threat:limits:daily-limit-unenforced`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:fees:admin-fee-change`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
