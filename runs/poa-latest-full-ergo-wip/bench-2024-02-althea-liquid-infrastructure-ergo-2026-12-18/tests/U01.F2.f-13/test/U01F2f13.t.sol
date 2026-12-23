// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract U01F2f13Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal nonHolder = makeAddr("nonHolder");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant REVENUE = 1_000;

    function setUp() public {
        revenue = new TestERC20A();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = address(revenue);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        revenue.mint(address(erc), REVENUE);
    }

    function test_U01F2f13_ZeroApprovalBurnZeroLocksEpochPayouts() public {
        erc.approveHolder(address(0));
        assertTrue(erc.isApprovedHolder(address(0)), "zero is allowlisted");

        // burn(0) is permissionless and registers the zero recipient because
        // its pre-transfer balance is always zero.
        vm.prank(nonHolder);
        erc.burn(0);

        vm.roll(erc.LastDistribution() + PERIOD);

        // The zero entry is reached after Alice and Bob. The standard token's
        // zero-recipient revert rolls the whole batch back, leaving both users unpaid.
        vm.prank(keeper);
        vm.expectRevert(bytes("ERC20: transfer to the zero address"));
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 0, "alice receives nothing");
        assertEq(revenue.balanceOf(bob), 0, "bob receives nothing");
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "all epoch revenue remains locked in the ERC20"
        );
        assertFalse(erc.LockedForDistribution(), "the batch rolls back atomically");

        // A second attempt reaches the same reverting entry. Removing the
        // accepted zero approval is the in-contract recovery path.
        vm.prank(keeper);
        vm.expectRevert(bytes("ERC20: transfer to the zero address"));
        erc.distribute(3);

        erc.disapproveHolder(address(0));
        vm.prank(keeper);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 500, "alice is paid after recovery");
        assertEq(revenue.balanceOf(bob), 500, "bob is paid after recovery");
        assertFalse(erc.LockedForDistribution(), "the epoch can finish");
    }

    function test_U01F2f13_Control_UnapprovedZeroBurnSkipsEntryAndCompletes()
        public
    {
        vm.prank(nonHolder);
        erc.burn(0);
        assertFalse(erc.isApprovedHolder(address(0)), "zero is not allowlisted");

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 500, "alice receives her share");
        assertEq(revenue.balanceOf(bob), 500, "bob receives his share");
        assertEq(revenue.balanceOf(address(0)), 0, "no zero payout is sent");
        assertFalse(erc.LockedForDistribution(), "normal distribution completes");
    }
}
