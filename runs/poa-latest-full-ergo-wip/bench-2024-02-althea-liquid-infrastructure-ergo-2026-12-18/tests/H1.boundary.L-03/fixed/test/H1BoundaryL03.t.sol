// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice Models an ERC20 revenue token that can block transfers to a listed
/// recipient, as USDC-style blocklists do. The reverting recipient is external
/// to the LiquidInfrastructure contracts.
contract BlocklistRevenueToken is TestERC20A {
    mapping(address => bool) public blocked;

    function setBlocked(address account, bool value) external {
        blocked[account] = value;
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        require(!blocked[to], "recipient blocked by revenue token");
        return super.transfer(to, amount);
    }
}

contract H1BoundaryL03Test is Test {
    LiquidInfrastructureERC20 internal erc;
    BlocklistRevenueToken internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant PERIOD = 5;

    function setUp() public {
        revenue = new BlocklistRevenueToken();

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
    }

    function _startEpochWithAlicePaid() internal {
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        // The first holder is paid and the cursor stops before bob. The lock
        // therefore persists in a later transaction when bob's transfer reverts.
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "alice paid before bob fails");
        assertTrue(erc.LockedForDistribution(), "epoch remains locked");
    }

    function test_H1BoundaryL03_RevertingRecipientFreezesEpochAndWorkaroundDropsPayout()
        public
    {
        _startEpochWithAlicePaid();
        revenue.setBlocked(bob, true);

        // A single reverting recipient rolls back the whole batch, including
        // any payout that might have preceded it in the same call.
        vm.expectRevert("recipient blocked by revenue token");
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "bob's failure keeps epoch locked");
        assertEq(revenue.balanceOf(bob), 0, "bob unpaid");
        assertEq(revenue.balanceOf(address(erc)), 100, "bob's revenue stuck");

        // While locked, ordinary holder exits and supply changes are frozen.
        vm.prank(alice);
        vm.expectRevert("distribution in progress");
        erc.transfer(bob, 1);

        vm.prank(alice);
        vm.expectRevert("distribution in progress");
        erc.burn(1);

        vm.expectRevert("distribution in progress");
        erc.mint(alice, 1);

        // The direct owner workaround restores liveness by dropping the blocked
        // recipient from the epoch, but his entitlement has already been
        // erased by the snapshot and is not recoverable after finalization.
        erc.disapproveHolder(bob);
        erc.distribute(1);

        assertFalse(erc.LockedForDistribution(), "workaround finalizes epoch");
        assertEq(erc.LastDistribution(), block.number, "epoch marked complete");
        assertEq(revenue.balanceOf(bob), 0, "bob receives none of his 100");
        assertEq(
            revenue.balanceOf(address(erc)),
            100,
            "bob's unpaid revenue remains trapped"
        );
    }

    function test_H1BoundaryL03_Control_NormalRecipientsAllPaid() public {
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(revenue.balanceOf(bob), 100, "bob paid in full");
        assertEq(revenue.balanceOf(address(erc)), 0, "all revenue paid");
        assertFalse(erc.LockedForDistribution(), "epoch finalized normally");
        assertEq(erc.LastDistribution(), block.number, "normal epoch completed");
    }
}
