# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| M-01 | [[M-01] - MintPass is sold for ETH but NFTMinter never checks or consumes it](#m-01---mintpass-is-sold-for-eth-but-nftminter-never-checks-or-consumes-it) |
| L-01 | [[L-01] - MintPass minter can burn any holder's passes without allowance and mint unlimited passes](#l-01---mintpass-minter-can-burn-any-holders-passes-without-allowance-and-mint-unlimited-passes) |
| L-02 | [[L-02] - MAX_PER_WALLET is enforced per msg.sender only and is bypassed with extra addresses](#l-02---maxperwallet-is-enforced-per-msgsender-only-and-is-bypassed-with-extra-addresses) |

The report contains 3 issues, with severity distribution 0 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-010`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 24s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [M-01] - MintPass is sold for ETH but NFTMinter never checks or consumes it

MintPass.purchase sells PASS tokens at 0.01 ETH each, and the minter role can burn them, which implies passes are redeemed for mints. NFTMinter has no reference to MintPass: whitelistMint and publicMint never require or burn a pass and charge the full PRICE in ETH. Buyers of passes pay for a token that grants nothing.

### Severity

- **Impact**: Medium: Pass buyers lose the value of their purchase; the pass mechanism does not work.
- **Likelihood**: Medium: Affects every pass purchase.
- **Source nodes**: `dynamic:threat:pass:not-integrated`
- **Location**: `MintPass.sol` lines 31-36; NFTMinter.sol 72-97, `MintPass.purchase, NFTMinter.whitelistMint, publicMint`

### Proof of Concept

1. Buyer calls MintPass.purchase(1) with 0.01 ETH and receives 1e18 PASS.
2. Buyer calls NFTMinter.publicMint(1): it still requires 0.05 ETH and ignores the pass.

### Remediation

Integrate MintPass into NFTMinter (burn a pass per mint or give pass holders a discount), or do not sell passes.

## [L-01] - MintPass minter can burn any holder's passes without allowance and mint unlimited passes

burnFrom burns from any address without checking an allowance, and mintTo has no cap. Whoever the owner sets as minter can destroy paid-for passes of any user or dilute them by minting for free.

### Severity

- **Impact**: Medium: Users' purchased passes can be destroyed.
- **Likelihood**: Low: Requires the trusted minter role to misbehave or be compromised.
- **Source nodes**: `dynamic:threat:pass:minter-burn-without-allowance`
- **Location**: `MintPass.sol` lines 38-44, `mintTo, burnFrom`

### Proof of Concept

1. Owner sets Minter.
2. Minter calls burnFrom(victim, balanceOf(victim)).

### Remediation

Use `_spendAllowance(from, msg.sender, amount)` in burnFrom (or burn only from the caller) and cap mintTo.

## [L-02] - MAX_PER_WALLET is enforced per msg.sender only and is bypassed with extra addresses

The per-wallet cap counts mints by msg.sender. During the public sale a buyer can mint from any number of fresh addresses (or contracts) and transfer the NFTs to one wallet, so the cap does not limit concentration.

### Severity

- **Impact**: Low: Fair-distribution limit is ineffective; no funds are lost.
- **Likelihood**: High: Trivial with multiple EOAs.
- **Source nodes**: `dynamic:threat:limits:wallet-cap-sybil`
- **Location**: `NFTMinter.sol` lines 86-97, `_mintChecked`

### Proof of Concept

1. Buyer mints 5 from address A and 5 from address B.
2. Both transfer to wallet C, which holds 10.

### Remediation

Accept as a soft limit, or use signatures/allowlists per identity.

## Non-production outcomes

| Candidate | Triage classification | Demotion reason |
| --- | --- | --- |
| reveal can be called only once, so a wrong base URI cannot be fixed | `defensive-hardening` | Admin input mistake; Low at most and not a production bug. |

## Goal search coverage

- `dynamic:threat:reentrancy:safemint-callback`: no finding (counters and totalMinted are updated before _safeMint)
- `dynamic:threat:merkle:whitelist-leaf`: no finding (leaf is bound to msg.sender; 20-byte preimage cannot collide with 64-byte inner nodes)
- `dynamic:threat:pass:not-integrated`: 1 finding (promoted)
- `dynamic:threat:pass:minter-burn-without-allowance`: 1 finding (promoted)
- `dynamic:threat:limits:wallet-cap-sybil`: 1 finding (promoted)
- `dynamic:threat:metadata:one-shot-reveal`: 1 candidate (demoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
