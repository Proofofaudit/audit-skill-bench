# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - recoverUnsoldTokens can be called repeatedly and buy stays open after the auction ends, so the seller can take tokens buyers paid for](#h-01---recoverunsoldtokens-can-be-called-repeatedly-and-buy-stays-open-after-the-auction-ends-so-the-seller-can-take-tokens-buyers-paid-for) |
| H-02 | [[H-02] - AuctionFactory creates auctions without transferring the tokens for sale](#h-02---auctionfactory-creates-auctions-without-transferring-the-tokens-for-sale) |
| M-01 | [[M-01] - buy refunds excess ETH before updating tokensSold, allowing reentrancy that oversells the auction](#m-01---buy-refunds-excess-eth-before-updating-tokenssold-allowing-reentrancy-that-oversells-the-auction) |
| M-02 | [[M-02] - Token transfer return values are ignored](#m-02---token-transfer-return-values-are-ignored) |
| L-01 | [[L-01] - Purchase cost rounds down, so small purchases pay less than the price or nothing](#l-01---purchase-cost-rounds-down-so-small-purchases-pay-less-than-the-price-or-nothing) |
| L-02 | [[L-02] - AuctionFactory does not compile: DutchAuction is not imported](#l-02---auctionfactory-does-not-compile-dutchauction-is-not-imported) |

The report contains 6 issues, with severity distribution 2 high, 2 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `forefy-autonomous-audit-case-007`
- Repository: `unavailable`
- Commit: `unavailable` (benchmark case src/, not a git checkout)
- Elapsed time: `0m 58s`
- Models used: `claude-opus-5.5`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, hand-executed; see run.md)`

## [H-01] - recoverUnsoldTokens can be called repeatedly and buy stays open after the auction ends, so the seller can take tokens buyers paid for

recoverUnsoldTokens has no settled flag and does not reduce `tokensForSale - tokensSold`, so the seller can call it again and again, each time sending `unsold` tokens out of the contract. buy has no end-time check, so after the duration buyers can still buy at reservePrice from the same pool. A seller who recovers unsold tokens (once or repeatedly) leaves the auction without the tokens that later buyers pay for; with the unchecked transfer those buyers pay ETH and receive nothing, and the seller withdraws their ETH with withdrawProceeds. The `settled` variable and AlreadySettled error are declared but never used.

### Severity

- **Impact**: High: Buyers lose the ETH they paid, or tokens owed to earlier purchases are taken by the seller.
- **Likelihood**: Medium: The seller (an untrusted factory user) only needs to call recoverUnsoldTokens more than once or before late buys.
- **Source nodes**: `dynamic:threat:lifecycle:repeat-recover-and-late-buy`
- **Location**: `DutchAuction.sol` lines 58-71, 81-89, `recoverUnsoldTokens, buy`

### Proof of Concept

1. Seller funds the auction with 100 tokens; 40 are sold during the auction.
2. After the end, Seller calls recoverUnsoldTokens twice: 60 + 40 tokens leave the contract.
3. The contract is empty; Buyer calls buy(10) at reserve price, pays ETH, and the transfer fails silently (false-returning token) or reverts; Seller withdraws all ETH.

### Remediation

Set `settled` in recoverUnsoldTokens and require `!settled`; reject buys after the end time or after settlement; set tokensSold = tokensForSale on recovery.

## [H-02] - AuctionFactory creates auctions without transferring the tokens for sale

createAuction deploys a DutchAuction with tokensForSale but never pulls tokens from the seller, and DutchAuction never checks its balance. Auctions registered as genuine in `isAuction` can be completely unfunded, so buyers pay ETH and, with the unchecked transfer, receive nothing, while the seller withdraws the ETH.

### Severity

- **Impact**: High: Buyers of an unfunded auction lose their ETH.
- **Likelihood**: Medium: Any account can create an auction and buyers rely on the factory's isAuction registry.
- **Source nodes**: `dynamic:threat:factory:unfunded-auction`
- **Location**: `AuctionFactory.sol` lines 36-59, `createAuction`

### Proof of Concept

1. Seller calls createAuction(token, ..., 1000e18) without sending tokens.
2. Buyer calls buy(10e18) with the required ETH; token.transfer returns false (or reverts for an OZ token).
3. With a false-returning token, Seller withdraws Buyer's ETH.

### Remediation

Transfer tokensForSale from the seller to the new auction in createAuction (safeTransferFrom) and verify the balance.

## [M-01] - buy refunds excess ETH before updating tokensSold, allowing reentrancy that oversells the auction

buy checks `tokensSold + tokenAmount <= tokensForSale`, then sends the excess ETH to msg.sender with a raw call, and only afterwards increases tokensSold. A buyer contract that overpays re-enters buy from its receive function while tokensSold is unchanged, so both purchases pass the cap check and tokensSold ends above tokensForSale. remainingTokens and recoverUnsoldTokens then underflow and revert, and the auction sells more tokens than offered when the contract holds extra tokens.

### Severity

- **Impact**: Medium: Sale cap is broken and the seller can no longer recover unsold tokens.
- **Likelihood**: Medium: Any buyer contract can do it by overpaying.
- **Source nodes**: `dynamic:threat:reentrancy:refund-before-accounting`
- **Location**: `DutchAuction.sol` lines 58-70, `buy`

### Proof of Concept

1. Auction offers 100 tokens and holds 150.
2. Attacker contract calls buy(100) with 1 wei extra; in receive() it calls buy(50) with 1 wei extra.
3. Both succeed: tokensSold = 150 > tokensForSale = 100; recoverUnsoldTokens reverts on underflow.

### Remediation

Update tokensSold and transfer tokens before refunding (checks-effects-interactions) and add a reentrancy guard.

## [M-02] - Token transfer return values are ignored

token.transfer results are not checked. With a token that returns false, buy takes the buyer's ETH and records the sale without delivering tokens.

### Severity

- **Impact**: High: Buyers pay and receive no tokens.
- **Likelihood**: Low: Only for tokens that return false instead of reverting.
- **Source nodes**: `dynamic:threat:token:unchecked-transfer`
- **Location**: `DutchAuction.sol` lines 69, 86, `buy, recoverUnsoldTokens`

### Proof of Concept

1. Auction token returns false when balance is insufficient.
2. Buyer buys; the ETH stays in the auction and no tokens arrive.

### Remediation

Use SafeERC20.safeTransfer.

## [L-01] - Purchase cost rounds down, so small purchases pay less than the price or nothing

`cost = tokenAmount * price / 1e18` truncates. When `tokenAmount * price < 1e18` the cost is zero, so a buyer can take small amounts for free and repeat; in general each buy underpays by up to 1 wei.

### Severity

- **Impact**: Low: Loss per call is dust unless price is very low relative to token units.
- **Likelihood**: Medium: Anyone can submit tiny buys.
- **Source nodes**: `dynamic:threat:pricing:cost-rounding`
- **Location**: `DutchAuction.sol` lines 61, `buy`

### Proof of Concept

1. price = 1e9 wei per token.
2. Buyer calls buy(1e9 - 1) with msg.value = 0; cost = 0 and the tokens are transferred.

### Remediation

Round the cost up (mulDiv with rounding up) and reject zero-cost buys.

## [L-02] - AuctionFactory does not compile: DutchAuction is not imported

AuctionFactory.sol references `DutchAuction` but does not import DutchAuction.sol (solc error 7920, undeclared identifier). The factory cannot be built or deployed as written.

### Severity

- **Impact**: Low: Build failure only.
- **Likelihood**: High: Deterministic compile error.
- **Source nodes**: `dynamic:threat:build:compile-error`
- **Location**: `AuctionFactory.sol` lines 47, `createAuction`

### Proof of Concept

1. Compile AuctionFactory.sol.
2. Compilation fails at line 47.

### Remediation

Import DutchAuction from ./DutchAuction.sol (and resolve the duplicate IERC20 declaration).

## Non-production outcomes

None.

## Goal search coverage

- `dynamic:threat:lifecycle:repeat-recover-and-late-buy`: 1 finding (promoted)
- `dynamic:threat:reentrancy:refund-before-accounting`: 1 finding (promoted)
- `dynamic:threat:factory:unfunded-auction`: 1 finding (promoted)
- `dynamic:threat:pricing:cost-rounding`: 1 finding (promoted)
- `dynamic:threat:token:unchecked-transfer`: 1 finding (promoted)
- `dynamic:threat:build:compile-error`: 1 finding (promoted)
- `goal-roaming`: no additional finding

## Property provenance

- Status: `not-planned`
- Reason: `property-implementation-track-not-declared` (property lenses not run in reduced mode)

## Property implementation coverage

- Status: `unavailable`
- Reason: `property-implementation-not-completed`
