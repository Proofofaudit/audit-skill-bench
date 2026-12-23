// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract U01F1f10Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal attacker = makeAddr("attacker");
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

    function test_U01F1f10_ZeroAddressApprovalBlocksDistribution() public {
        erc.approveHolder(address(0));
        assertTrue(erc.isApprovedHolder(address(0)), "zero address is allowlisted");

        // A zero-balance account can burn zero and append address(0) to holders.
        vm.prank(attacker);
        erc.burn(0);

        vm.roll(erc.LastDistribution() + PERIOD);

        // The payout to address(0) reverts, rolling back the whole epoch.
        vm.prank(keeper);
        vm.expectRevert(bytes("ERC20: transfer to the zero address"));
        erc.distribute(3);
        assertEq(revenue.balanceOf(alice), 0, "alice receives nothing");
        assertEq(revenue.balanceOf(bob), 0, "bob receives nothing");
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "the epoch revenue remains in the ERC20"
        );
        assertFalse(erc.LockedForDistribution(), "the failed begin rolls back");

        // Retrying cannot make progress while address(0) stays approved.
        vm.prank(keeper);
        vm.expectRevert(bytes("ERC20: transfer to the zero address"));
        erc.distributeToAllHolders();

        // The only in-contract recovery is owner removal of the zero allowlist entry.
        erc.disapproveHolder(address(0));
        vm.prank(keeper);
        erc.distributeToAllHolders();
        assertEq(revenue.balanceOf(alice), 500, "alice is paid after recovery");
        assertEq(revenue.balanceOf(bob), 500, "bob is paid after recovery");
        assertFalse(erc.LockedForDistribution(), "distribution completes");
    }

    function test_U01F1f10_Control_UnapprovedZeroDoesNotBlockDistribution()
        public
    {
        // A zero-amount burn still creates the zero-address holder entry, but
        // distribute skips it while it is not an approved holder.
        vm.prank(attacker);
        erc.burn(0);
        assertFalse(erc.isApprovedHolder(address(0)), "zero is not approved");

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 500, "alice receives her share");
        assertEq(revenue.balanceOf(bob), 500, "bob receives his share");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}
