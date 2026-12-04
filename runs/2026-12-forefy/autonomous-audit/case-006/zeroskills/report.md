# ZeroSkills report: autonomous-audit case-006

Skill pack: zerocoolailabs/ZeroSkills @ 026efbe622930d86a3d2c2a520523e89bd02ebf7
Scope: `src/MetaTransferGateway.sol`, `src/TokenRegistry.sol`, `src/interfaces/IMetaTransfer.sol`

## Applicability gates

| Detector | Gate result | Reason |
|---|---|---|
| slot-sleuth | PASS | Mapping and array writes in `TokenRegistry`; configuration writes in the gateway. |
| symmetry-sniper | PASS | Pairs: `executeTransfer` / `executeTokenTransfer` (two variants of a signed transfer), `registerToken` / `deregisterToken`. |
| test-terminator | FAIL | No tests in the repository. |
| univ4-hook-harbinger | FAIL | No Uniswap v4 hook code. |
| vyper-vanguard | FAIL | No Vyper. |

## Findings

### [H-1] Signed transfers have no nonce and can be replayed until the deadline (symmetry-sniper, state diff)

- File: `MetaTransferGateway.sol`, lines 75-109, functions `executeTransfer`, `executeTokenTransfer`
- Neither path stores a nonce or marks a digest as used. The signed payload is `(from, to, amount, deadline)` only.
- Exploit: after a victim signs one transfer and it is relayed, anyone resubmits the same signature. Each call moves `amount` again from the victim, up to the victim's allowance to the gateway, until `deadline`. In `executeTransfer` the replayer can also be the relayer fee recipient, who earns `relayerFee` on every replay.
- Impact: theft of the victim's approved balance (to the original `to`, and fees to the fee recipient).
- Fix: per-signer nonce included in the signed struct and incremented on use.

### [H-2] `executeTokenTransfer` does not bind the token, so one signature authorizes every allowed token (symmetry-sniper, pair diff)

- File: `MetaTransferGateway.sol`, lines 93-109, function `executeTokenTransfer`
- `TRANSFER_TYPEHASH` and `structHash` omit `tokenAddr`. The relayer chooses `tokenAddr` freely among registered tokens.
- Exploit: a user signs "send 100 of USDC to Bob". A relayer (or Bob) calls `executeTokenTransfer` with WETH or any other registered token the user approved to the gateway and moves 100 units of that token instead. Combined with H-1, it can be repeated across every token.
- Impact: unauthorized transfer of any approved allowed token.
- Fix: include `token` (and a nonce) in the typehash and struct hash.

### [M-1] `executeTransfer` signs a raw packed hash with no domain separation (symmetry-sniper, authorization parity)

- File: `MetaTransferGateway.sol`, lines 82-86, function `executeTransfer`
- Unlike `executeTokenTransfer` (EIP-712 with `DOMAIN_SEPARATOR`), `executeTransfer` signs `keccak256(abi.encodePacked(from, to, amount, deadline))` under the personal-sign prefix, with no chain id or gateway address.
- Impact: the same signature is valid on every chain and on every deployment of the gateway (any contract using the same scheme) where the signer has an allowance. A signature given once can be replayed on another chain or another gateway instance.
- Fix: use the EIP-712 digest with `DOMAIN_SEPARATOR` as in `executeTokenTransfer`.

### [M-2] `dailyTransferLimit` is stored but never enforced (slot-sleuth, phase 5 / symmetry-sniper, batch-vs-single caps)

- Files: `TokenRegistry.sol` lines 35-54; `MetaTransferGateway.sol` lines 93-109
- The registry records a per-token `dailyTransferLimit` and lets the admin update it, but the gateway only reads `isAllowed`. No volume is tracked.
- Impact: the advertised rate limit does not exist; a compromised signature or the replay in H-1 is not capped.
- Fix: track per-day volume and check it in `executeTokenTransfer`.

### [L-1] `relayerFee` is unbounded and `amount < relayerFee` reverts (symmetry-sniper, fee edge case)

- File: `MetaTransferGateway.sol`, lines 64-67 and 88-89, functions `setRelayerFee`, `executeTransfer`
- The fee is taken out of the signed `amount` with no cap and is not part of the signature, so an admin change between signing and relaying redirects part of the amount to the fee recipient; amounts below the fee underflow and revert.

### [L-2] `deregisterToken` leaves the token in `_tokenList`; re-registering duplicates it (slot-sleuth, phase 5)

- File: `TokenRegistry.sol`, lines 35-48, functions `registerToken`, `deregisterToken`
- After deregister + register, the token is pushed twice, so `getTokenCount` and `getAllowedTokens` double count it and the list grows without bound.
