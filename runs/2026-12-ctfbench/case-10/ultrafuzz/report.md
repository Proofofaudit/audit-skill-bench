# Ultrafuzz report

| Issue id | Title |
| --- | --- |
| H-01 | [[H-01] - Liquidation condition is inverted: positions become liquidatable only after they are already 10% underwater](#h-01---liquidation-condition-is-inverted-positions-become-liquidatable-only-after-they-are-already-10-underwater) |
| H-02 | [[H-02] - Lender has no way to withdraw liquidity or repaid tokens](#h-02---lender-has-no-way-to-withdraw-liquidity-or-repaid-tokens) |
| M-01 | [[M-01] - Interest term truncates to zero, so loans accrue no interest for about ten years](#m-01---interest-term-truncates-to-zero-so-loans-accrue-no-interest-for-about-ten-years) |
| L-01 | [[L-01] - Stray closing brace puts `isLiquidatable` and `liquidate` outside the contract, so the file does not compile](#l-01---stray-closing-brace-puts-isliquidatable-and-liquidate-outside-the-contract-so-the-file-does-not-compile) |
| L-02 | [[L-02] - Borrowing zero tokens locks the collateral, and a later borrow overwrites it](#l-02---borrowing-zero-tokens-locks-the-collateral-and-a-later-borrow-overwrites-it) |

The report contains 5 issues, with severity distribution 2 high, 1 medium, and 2 low.

Ultrafuzz is an automated smart-contract fuzzing campaign assistant. Issues below are machine-generated findings that must be manually validated. This report is not a security review and does not guarantee the protocol is secure.

## Run summary

- Run ID: `ctfbench-case-10-ultrafuzz`
- Repository: `unavailable`
- Commit: `unavailable`
- Elapsed time: `~0m 41s (share of a 7m 38s single-session run over 11 cases)`
- Models used: `Claude (Kiro workflow default model; the exact model version string is not exposed inside the session)`
- Tokens used: `unavailable`
- Estimated spend: `unavailable`
- Audit profile: `default (reduced, manually executed; see run.md)`

Target: `src/Contract.sol`, `MinimalLending`, an ETH-collateralised token loan with Taylor-series interest and liquidation.

## [H-01] - Liquidation condition is inverted: positions become liquidatable only after they are already 10% underwater

Liquidator can only liquidate once `debt * 100 >= collateralValue * 110`, which leads to healthy-threshold breaches and even underwater loans being non-liquidatable. A loan with collateral worth 105% or 95% of the debt cannot be liquidated; it becomes liquidatable only when collateral is worth at most debt / 1.1, when a liquidator would pay more tokens than the collateral is worth. No rational liquidator acts, so the lender carries the bad debt.

### Severity

- **Impact**: High: The lender's lent tokens are lost as bad debt whenever prices fall.
- **Likelihood**: Medium: Needs an ETH price drop, a normal market event.
- **Source nodes**: `dynamic:threat:liquidation:threshold`, `goal-roaming`, `market-exhaustion-boundaries`

### Proof of Concept

1. Borrower borrows 1000 tokens against 1 ETH at a price of 2000.
2. Price drops to 1050 then 950: `isLiquidatable` is false.
3. At 909 it becomes true, but the liquidator must pay 1000 tokens for 909 tokens of ETH.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "../patched/Contract.sol";

contract Tok is ERC20 {
    constructor() ERC20("T", "T") { _mint(msg.sender, 1e30); }
}

contract Oracle is IPriceOracle {
    uint256 public p = 2000e18; // 1 ETH = 2000 tokens
    function set(uint256 x) external { p = x; }
    function getPrice() external view returns (uint256) { return p; }
}

contract LendingTest is Test {
    Tok token;
    Oracle oracle;
    MinimalLending lend;
    address borrower = address(0xB0);
    address liquidator = address(0x11);

    function setUp() public {
        token = new Tok();
        oracle = new Oracle();
        lend = new MinimalLending(address(token), address(oracle));
        token.approve(address(lend), type(uint256).max);
        lend.depositLiquidity(1_000_000e18);
        vm.deal(borrower, 10 ether);
        token.transfer(liquidator, 1_000_000e18);
        vm.prank(liquidator);
        token.approve(address(lend), type(uint256).max);
    }

    function test_interestTruncatesToZero() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        vm.warp(block.timestamp + 365 days);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "no interest after 1 year (expected ~10%)");
        vm.warp(block.timestamp + 365 days * 9 - 1);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "still no interest after ~10 years");
    }

    function test_liquidationThresholdInverted() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        // collateral value 1050 tokens vs 1000 debt: below the 110% threshold, should be liquidatable
        oracle.set(1050e18);
        assertFalse(lend.isLiquidatable(borrower));
        // collateral value 950 < debt 1000: underwater, still not liquidatable
        oracle.set(950e18);
        assertFalse(lend.isLiquidatable(borrower));
        // only once collateral value <= debt / 1.1
        oracle.set(909e18);
        assertTrue(lend.isLiquidatable(borrower));
        // liquidator must pay 1000 tokens for collateral worth 909: no rational liquidator, lender holds bad debt
    }

    function test_zeroPrincipalBorrowLocksCollateral() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(0);
        vm.prank(borrower);
        vm.expectRevert(bytes("No active loan"));
        lend.repayLoan();
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(100e18); // overwrites the first loan record
        (uint256 c,,) = lend.loans(borrower);
        assertEq(c, 1 ether, "first 1 ETH collateral no longer tracked");
        assertEq(address(lend).balance, 2 ether);
    }
}
```

### Remediation

Compare in the direction of the threshold: liquidatable when `collateralValue * 100 < debt * LIQUIDATION_THRESHOLD`.

## [H-02] - Lender has no way to withdraw liquidity or repaid tokens

Owner deposits liquidity with `depositLiquidity`, which leads to the tokens (and all later repayments and liquidation payments) being locked, because the contract has no function that transfers tokens to the owner.

### Severity

- **Impact**: High: All lender capital and repayments are permanently locked.
- **Likelihood**: High: Applies to every deposit.
- **Source nodes**: `admin-config-boundaries`, `goal-roaming`

### Proof of Concept

1. Owner deposits 1,000,000 tokens.
2. Borrowers repay; the token balance grows.
3. No function sends tokens back to the owner.

### Remediation

Add an `onlyOwner` `withdrawLiquidity(uint256 amount)` that transfers available tokens to `owner`.

## [M-01] - Interest term truncates to zero, so loans accrue no interest for about ten years

Borrower can hold a loan for years and repay only the principal, which leads to the lender earning no interest. `INTEREST_RATE_PER_SECOND` is already scaled by 1e18 (about 10% a year), but `getCurrentDebt` divides `INTEREST_RATE_PER_SECOND * timeElapsed` by `scale` before the series, so `x` stays 0 until `timeElapsed` exceeds about 10 years, and even then is 1 wei of a 1e18-scaled exponent.

### Severity

- **Impact**: Medium: The lender loses all expected interest (about 10% a year) on every loan.
- **Likelihood**: High: Every loan is affected with no special state.
- **Source nodes**: `externalized-state-accounting`, `rounding-direction-audit`, `goal-roaming`

### Proof of Concept

1. Borrower borrows 1000 tokens against 1 ETH.
2. One year passes.
3. `getCurrentDebt` still returns exactly 1000 tokens; it is unchanged after ten years.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "../patched/Contract.sol";

contract Tok is ERC20 {
    constructor() ERC20("T", "T") { _mint(msg.sender, 1e30); }
}

contract Oracle is IPriceOracle {
    uint256 public p = 2000e18; // 1 ETH = 2000 tokens
    function set(uint256 x) external { p = x; }
    function getPrice() external view returns (uint256) { return p; }
}

contract LendingTest is Test {
    Tok token;
    Oracle oracle;
    MinimalLending lend;
    address borrower = address(0xB0);
    address liquidator = address(0x11);

    function setUp() public {
        token = new Tok();
        oracle = new Oracle();
        lend = new MinimalLending(address(token), address(oracle));
        token.approve(address(lend), type(uint256).max);
        lend.depositLiquidity(1_000_000e18);
        vm.deal(borrower, 10 ether);
        token.transfer(liquidator, 1_000_000e18);
        vm.prank(liquidator);
        token.approve(address(lend), type(uint256).max);
    }

    function test_interestTruncatesToZero() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        vm.warp(block.timestamp + 365 days);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "no interest after 1 year (expected ~10%)");
        vm.warp(block.timestamp + 365 days * 9 - 1);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "still no interest after ~10 years");
    }

    function test_liquidationThresholdInverted() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        // collateral value 1050 tokens vs 1000 debt: below the 110% threshold, should be liquidatable
        oracle.set(1050e18);
        assertFalse(lend.isLiquidatable(borrower));
        // collateral value 950 < debt 1000: underwater, still not liquidatable
        oracle.set(950e18);
        assertFalse(lend.isLiquidatable(borrower));
        // only once collateral value <= debt / 1.1
        oracle.set(909e18);
        assertTrue(lend.isLiquidatable(borrower));
        // liquidator must pay 1000 tokens for collateral worth 909: no rational liquidator, lender holds bad debt
    }

    function test_zeroPrincipalBorrowLocksCollateral() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(0);
        vm.prank(borrower);
        vm.expectRevert(bytes("No active loan"));
        lend.repayLoan();
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(100e18); // overwrites the first loan record
        (uint256 c,,) = lend.loans(borrower);
        assertEq(c, 1 ether, "first 1 ETH collateral no longer tracked");
        assertEq(address(lend).balance, 2 ether);
    }
}
```

### Remediation

Keep `x` in 1e18 fixed point: `uint256 x = INTEREST_RATE_PER_SECOND * timeElapsed;`, so `x2`, `x3` and `expApprox` use the scaled value.

## [L-01] - Stray closing brace puts `isLiquidatable` and `liquidate` outside the contract, so the file does not compile

Deployer cannot compile `Contract.sol` because the extra `}` on line 89 closes `MinimalLending` early, leaving `isLiquidatable` and `liquidate` as free functions that reference contract state; `forge build` fails with error 7858 at line 111. A version that drops these functions to compile ships with no liquidation at all.

### Severity

- **Impact**: Low: No deployed asset is at risk, but the contract cannot be deployed as written.
- **Likelihood**: High: Always.
- **Source nodes**: `project-discovery`, `setup-foundry`

### Proof of Concept

1. Run `forge build` on the unmodified source.
2. Compilation fails at line 111.

### Remediation

Delete the extra `}` after `repayLoan` so that `isLiquidatable` and `liquidate` are contract members.

## [L-02] - Borrowing zero tokens locks the collateral, and a later borrow overwrites it

User calls `borrow(0)` with ETH, which leads to a loan with `principal == 0`: `repayLoan` reverts with `No active loan`, and the next `borrow` passes the `principal == 0` check and overwrites the record, so the first collateral is no longer tracked and cannot be recovered.

### Severity

- **Impact**: Medium: The user's ETH collateral is locked.
- **Likelihood**: Low: Requires the user to submit a zero borrow amount.
- **Source nodes**: `state-machine-boundaries`

### Proof of Concept

1. User calls `borrow{value: 1 ether}(0)`.
2. `repayLoan` reverts.
3. User borrows again; the first 1 ETH is untracked.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "../patched/Contract.sol";

contract Tok is ERC20 {
    constructor() ERC20("T", "T") { _mint(msg.sender, 1e30); }
}

contract Oracle is IPriceOracle {
    uint256 public p = 2000e18; // 1 ETH = 2000 tokens
    function set(uint256 x) external { p = x; }
    function getPrice() external view returns (uint256) { return p; }
}

contract LendingTest is Test {
    Tok token;
    Oracle oracle;
    MinimalLending lend;
    address borrower = address(0xB0);
    address liquidator = address(0x11);

    function setUp() public {
        token = new Tok();
        oracle = new Oracle();
        lend = new MinimalLending(address(token), address(oracle));
        token.approve(address(lend), type(uint256).max);
        lend.depositLiquidity(1_000_000e18);
        vm.deal(borrower, 10 ether);
        token.transfer(liquidator, 1_000_000e18);
        vm.prank(liquidator);
        token.approve(address(lend), type(uint256).max);
    }

    function test_interestTruncatesToZero() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        vm.warp(block.timestamp + 365 days);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "no interest after 1 year (expected ~10%)");
        vm.warp(block.timestamp + 365 days * 9 - 1);
        assertEq(lend.getCurrentDebt(borrower), 1000e18, "still no interest after ~10 years");
    }

    function test_liquidationThresholdInverted() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(1000e18);
        // collateral value 1050 tokens vs 1000 debt: below the 110% threshold, should be liquidatable
        oracle.set(1050e18);
        assertFalse(lend.isLiquidatable(borrower));
        // collateral value 950 < debt 1000: underwater, still not liquidatable
        oracle.set(950e18);
        assertFalse(lend.isLiquidatable(borrower));
        // only once collateral value <= debt / 1.1
        oracle.set(909e18);
        assertTrue(lend.isLiquidatable(borrower));
        // liquidator must pay 1000 tokens for collateral worth 909: no rational liquidator, lender holds bad debt
    }

    function test_zeroPrincipalBorrowLocksCollateral() public {
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(0);
        vm.prank(borrower);
        vm.expectRevert(bytes("No active loan"));
        lend.repayLoan();
        vm.prank(borrower);
        lend.borrow{value: 1 ether}(100e18); // overwrites the first loan record
        (uint256 c,,) = lend.loans(borrower);
        assertEq(c, 1 ether, "first 1 ETH collateral no longer tracked");
        assertEq(address(lend).balance, 2 ether);
    }
}
```

### Remediation

Require `borrowAmount > 0` in `borrow` and check for an existing loan with `loans[msg.sender].collateral == 0`.

## Property implementation coverage

`unavailable` (stateful invariant pipeline not run in this reduced mode).

## Goal search coverage

Threat goals and class goals were derived per case from the threat model; see the source nodes on each issue.

## Non-production outcomes

| Outcome | Classification | Reason |
| --- | --- | --- |
| Oracle price is used without staleness or manipulation checks | `spec-gated` | `IPriceOracle` is a trusted dependency whose behaviour is not specified; making it lie is a trusted-boundary failure. |
