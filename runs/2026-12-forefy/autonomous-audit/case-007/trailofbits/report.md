# Trail of Bits skills: solo run on forefy autonomous-audit case-007

Skill repo: trailofbits/skills @ 149d7b21f4067765b82e67029730b42d228ef4b4. The repo has no EVM vulnerability scanner (its scanners cover Algorand, Cairo, Cosmos, Solana, Substrate and TON), so the run follows the Smart Contract Security and Code Auditing plugins for Solidity: entry-point-analyzer, audit-context-building (inline), building-secure-contracts:secure-workflow-guide (report format below), token-integration-analyzer where tokens are integrated, dimensional-analysis (inline) where the code does unit arithmetic, and fp-check (standard verification) as the judging step. Scope: every .sol file in src/. Artifacts: `out/`.

## Entry points (entry-point-analyzer)

| Category | Functions |
|---|---|
| Public (unrestricted), state-changing | AuctionFactory.createAuction; DutchAuction.buy (payable), receive |
| Role-restricted | AuctionFactory.transferAdmin (admin); DutchAuction.withdrawProceeds, recoverUnsoldTokens (seller) |
| Restricted (review required) | DutchAuction.buy: refunds ETH to the caller before updating tokensSold |
| Contract-only | none |

## Step 1: Slither (23 results, 100 detectors, 6 contracts)

Triage: reentrancy in buy (TP, H-01), unchecked-transfer (TP, M-02), missing-zero-check on _seller (FP, always msg.sender of the factory), timestamp comparisons (informational, intended), low-level call (informational), `settled` never written (TP as dead state, folded into I-01), missing-inheritance, immutable-states, solc-version (informational). The shipped code does not compile (I-02).

## Step 2: Special features

No upgradeability. Not a token. Token integration: the sold token is arbitrary and is never deposited by the factory; return values unchecked; fee-on-transfer tokens would leave the auction short.

## Step 3: Visual inspection (inheritance-graph, function-summary, vars-and-auth; `out/printers.txt`)

function-summary: buy has no time check and no reentrancy guard. vars-and-auth: tokensSold written only in buy after the refund call; `settled` is never written.

## Step 4: Security properties

- tokensSold <= tokensForSale: violated through reentrancy from the refund call.
- Every auction holds the tokens it sells: violated (createAuction never transfers tokens).
- No purchase after the auction ends: violated (buy has no end check; it sells at reservePrice forever, including after recoverUnsoldTokens).
- Cost >= tokenAmount * price / 1e18 rounded up: violated (rounded down).

Echidna, Medusa and Manticore are not installed; the properties are documented for fuzzing and checked by manual reasoning (see run.md).

## Step 5: Manual review areas

Front-running: price decreases with time, so buyers wait; no MEV issue beyond that. No oracle, signatures or randomness.

## Findings (fp-check verdicts: all TRUE POSITIVE)

| ID | Severity | Title | Location |
|---|---|---|---|
| H-01 | High | Reentrancy in buy: refund sent before tokensSold is updated lets a buyer exceed tokensForSale | src/DutchAuction.sol:58-71 (`buy`) |
| M-01 | Medium | Auctions are never funded; buyers pay ETH for tokens the auction does not hold | src/AuctionFactory.sol:36-59 (`createAuction`) |
| M-02 | Medium | ERC20 transfer return values are ignored | src/DutchAuction.sol:69, 86 (`buy, recoverUnsoldTokens`) |
| M-03 | Medium | buy has no end check; sales continue at reserve price after the seller recovers unsold tokens | src/DutchAuction.sol:58-89 (`buy, recoverUnsoldTokens`) |
| L-01 | Low | Cost rounds down, so small purchases are free or underpaid | src/DutchAuction.sol:61 (`buy`) |
| I-01 | Informational | Unused state and interfaces: settled never written, DutchAuctionLike unused | src/DutchAuction.sol:20 (`-`) |
| I-02 | Informational | AuctionFactory does not compile: DutchAuction is not imported | src/AuctionFactory.sol:47 (`createAuction`) |

### H-01: Reentrancy in buy: refund sent before tokensSold is updated lets a buyer exceed tokensForSale

Severity: High. Location: src/DutchAuction.sol:58-71, `buy`.

buy checks tokensSold + tokenAmount <= tokensForSale, then sends the excess ETH to msg.sender with a full-gas call, and only afterwards increments tokensSold. A contract buyer overpays by 1 wei and re-enters buy from its receive function; each nested call passes the cap check against the stale tokensSold. The attacker can buy more than tokensForSale, taking tokens beyond the sale (any extra balance held by the auction) and leaving tokensSold > tokensForSale so remainingTokens/recoverUnsoldTokens underflow and revert.

Recommendation: Update tokensSold and transfer tokens before refunding; add nonReentrant.

### M-01: Auctions are never funded; buyers pay ETH for tokens the auction does not hold

Severity: Medium. Location: src/AuctionFactory.sol:36-59, `createAuction`.

createAuction deploys a DutchAuction but never transfers tokensForSale from the seller, and DutchAuction has no deposit function. Unless the seller sends tokens separately, buy's token.transfer fails; with a token that returns false the buyer's ETH is kept while no tokens are delivered (see M-02).

Recommendation: transferFrom the seller to the new auction in createAuction and check the received balance.

### M-02: ERC20 transfer return values are ignored

Severity: Medium. Location: src/DutchAuction.sol:69, 86, `buy, recoverUnsoldTokens`.

A token that returns false makes buy succeed and keep the buyer's ETH without delivering tokens. Tokens that return no data revert at the ABI decode.

Recommendation: Use SafeERC20.

### M-03: buy has no end check; sales continue at reserve price after the seller recovers unsold tokens

Severity: Medium. Location: src/DutchAuction.sol:58-89, `buy, recoverUnsoldTokens`.

buy never checks isFinished or the deadline. recoverUnsoldTokens does not update tokensSold or any flag, so after the seller recovers the unsold tokens the auction still accepts purchases of tokensForSale - tokensSold at reservePrice; those buys fail or (with false-returning tokens) take ETH for nothing. The seller can also call recoverUnsoldTokens again whenever the auction gets more tokens.

Recommendation: Reject buys after startTime + duration and mark the auction settled in recoverUnsoldTokens.

### L-01: Cost rounds down, so small purchases are free or underpaid

Severity: Low. Location: src/DutchAuction.sol:61, `buy`.

cost = tokenAmount * price / 1e18 truncates. When tokenAmount * price < 1e18 the cost is 0, and a buyer can repeatedly buy dust amounts for free (gas permitting); every purchase underpays by up to 1 wei.

Recommendation: Round the cost up (mulDiv with Rounding.Up) and require cost > 0.

### I-01: Unused state and interfaces: settled never written, DutchAuctionLike unused

Severity: Informational. Location: src/DutchAuction.sol:20, `-`.

`settled` is declared but never set, and the AlreadySettled/Underpaid/SoldOut errors are unused, which suggests missing settlement logic.

Recommendation: Implement settlement or remove the dead state.

### I-02: AuctionFactory does not compile: DutchAuction is not imported

Severity: Informational. Location: src/AuctionFactory.sol:47, `createAuction`.

AuctionFactory references DutchAuction without importing DutchAuction.sol (error 7920), so the factory cannot be deployed as written.

Recommendation: Import DutchAuction.sol (and drop the duplicate IERC20 declaration).

## fp-check: FALSE POSITIVE

- Zero-check on _seller: always the factory caller.
- Timestamp dependence in currentPrice: intended, miner influence is seconds.

## fp-check summary

7 TRUE POSITIVES, 2 FALSE POSITIVES (plus the Slither results triaged in Step 1).

## Action plan

1. [High] H-01: Update tokensSold and transfer tokens before refunding; add nonReentrant.
2. [Medium] M-01: transferFrom the seller to the new auction in createAuction and check the received balance.
3. [Medium] M-02: Use SafeERC20.
4. [Medium] M-03: Reject buys after startTime + duration and mark the auction settled in recoverUnsoldTokens.

## Checklist

- [x] Slither report triaged  - [x] Special features validated  - [x] Visual inspection
- [x] Properties documented (Echidna/Manticore not installed)  - [x] Manual review
