// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice A revenue token can reject a transfer to one particular holder,
/// as a USDC-style blocklist does. This condition is external to the
/// LiquidInfrastructure contracts.
contract RecipientBlockingRevenueToken is TestERC20A {
    mapping(address => bool) public blocked;

    function setBlocked(address account, bool value) external {
        blocked[account] = value;
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        require(!blocked[to], "revenue recipient blocked");
        return super.transfer(to, amount);
    }
}

contract H1InvariantL03Test is Test {
    LiquidInfrastructureERC20 internal erc;
    RecipientBlockingRevenueToken internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    uint256 internal constant PERIOD = 5;

    function setUp() public {
        revenue = new RecipientBlockingRevenueToken();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = carol;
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
        erc.mint(carol, 100);
    }

    function _startEpochAndPayAlice() internal {
        revenue.transfer(address(erc), 300);
        vm.roll(erc.LastDistribution() + PERIOD);

        // Alice is first in the holder array, so the first batch pays her and
        // leaves the shared cursor pointing at Bob and the epoch locked.
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "alice paid in first batch");
        assertTrue(erc.LockedForDistribution(), "epoch locked after first batch");
    }

    function test_H1InvariantL03_RevertingRecipientFreezesEpochAndDisapprovalErasesPayout()
        public
    {
        _startEpochAndPayAlice();
        revenue.setBlocked(bob, true);

        // The blocked recipient's transfer reverts the whole batch. The cursor
        // and the distribution lock are rolled back together, so the next call
        // reaches the same recipient.
        vm.expectRevert("revenue recipient blocked");
        erc.distribute(1);

        vm.expectRevert("revenue recipient blocked");
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "epoch remains locked");
        assertEq(revenue.balanceOf(bob), 0, "bob remains unpaid");
        assertEq(
            revenue.balanceOf(address(erc)),
            200,
            "bob and carol revenue remains in the contract"
        );

        // All holder exits and supply changes use the same lock, not only the
        // blocked holder's. Every holder is stuck while retries keep reverting.
        vm.prank(bob);
        vm.expectRevert("distribution in progress");
        erc.transfer(carol, 50);

        vm.prank(bob);
        vm.expectRevert("distribution in progress");
        erc.burn(1);

        vm.prank(carol);
        vm.expectRevert("distribution in progress");
        erc.transfer(alice, 50);

        vm.expectRevert("distribution in progress");
        erc.mint(alice, 1);

        // The direct owner workaround skips Bob and finishes the epoch for
        // Carol, but _endDistribution clears the entitlement snapshot while
        // Bob's 100-unit payout stays behind with no later claim path.
        erc.disapproveHolder(bob);
        erc.distribute(10);

        assertFalse(erc.LockedForDistribution(), "workaround completes epoch");
        assertEq(revenue.balanceOf(bob), 0, "bob receives none of his 100");
        assertEq(revenue.balanceOf(carol), 100, "carol receives her entitlement");
        assertEq(
            revenue.balanceOf(address(erc)),
            100,
            "bob's unpaid entitlement remains trapped"
        );
    }

    function test_H1InvariantL03_Control_AllRecipientsPaidAndCanExit() public {
        revenue.transfer(address(erc), 300);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(3);

        assertEq(revenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(revenue.balanceOf(bob), 100, "bob paid in full");
        assertEq(revenue.balanceOf(carol), 100, "carol paid in full");
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "no revenue left undistributed"
        );
        assertFalse(erc.LockedForDistribution(), "epoch finalized normally");

        vm.prank(bob);
        erc.transfer(carol, 40);
        assertEq(erc.balanceOf(bob), 60, "bob can transfer after distribution");
        assertEq(erc.balanceOf(carol), 140, "carol receives the transfer");
    }
}