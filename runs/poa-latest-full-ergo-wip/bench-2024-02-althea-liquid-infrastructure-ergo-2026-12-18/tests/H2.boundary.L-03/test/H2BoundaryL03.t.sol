// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice A revenue token whose balances can be rebased downward after the
/// LiquidInfrastructureERC20 entitlement snapshot.
contract RebasingRevenue is TestERC20A {
    function rebaseDown(address account, uint256 amount) external {
        _burn(account, amount);
    }
}

/// @notice A rebasing token that can switch to partial delivery: it returns
/// true even when it transfers less than the requested amount.
contract PartialDeliveryRevenue is TestERC20A {
    bool public partialDelivery;

    function rebaseDown(address account, uint256 amount) external {
        _burn(account, amount);
    }

    function setPartialDelivery(bool enabled) external {
        partialDelivery = enabled;
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        if (!partialDelivery) {
            return super.transfer(to, amount);
        }
        uint256 available = balanceOf(msg.sender);
        uint256 sent = amount < available ? amount : available;
        return super.transfer(to, sent);
    }
}

contract H2BoundaryL03Test is Test {
    uint256 internal constant PERIOD = 5;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal keeper = makeAddr("keeper");

    function _deploy(address revenueToken)
        internal
        returns (LiquidInfrastructureERC20)
    {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = carol;
        address[] memory distributable = new address[](1);
        distributable[0] = revenueToken;

        LiquidInfrastructureERC20 erc = new LiquidInfrastructureERC20(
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
        return erc;
    }

    function test_H2BoundaryL03_NegativeRebaseAfterEarlyBatchLocksLaterHolders()
        public
    {
        RebasingRevenue revenue = new RebasingRevenue();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue));
        revenue.transfer(address(erc), 300);

        // Alice is first in the holder array and is paid her full snapshot
        // entitlement: balance / supply = 300 / 300 = 1 per share.
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "early holder paid in full");
        assertEq(
            revenue.balanceOf(address(erc)),
            200,
            "two later claims remain backed"
        );

        // A negative rebase leaves only 50 tokens against Bob and Carol's
        // fixed 100-token entitlements each.
        revenue.rebaseDown(address(erc), 150);
        assertEq(
            revenue.balanceOf(address(erc)),
            50,
            "rebase leaves the epoch undercollateralized"
        );

        // The standard token transfer for Bob's fixed 100-token entitlement
        // reverts, rolling back the batch and leaving the epoch locked on Bob.
        vm.expectRevert();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "epoch stays locked on Bob");
        assertEq(revenue.balanceOf(bob), 0, "Bob is unpaid");
        assertEq(revenue.balanceOf(carol), 0, "Carol is unpaid");

        vm.expectRevert();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "retry fails at the same holder");

        // The only owner workaround is to skip the unpaid holders. Finishing
        // the epoch deletes their claims while Alice keeps her pre-rebase payout.
        erc.disapproveHolder(bob);
        erc.disapproveHolder(carol);
        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 100, "early holder keeps full payout");
        assertEq(revenue.balanceOf(bob), 0, "Bob permanently loses his claim");
        assertEq(revenue.balanceOf(carol), 0, "Carol permanently loses her claim");
        assertEq(
            revenue.balanceOf(address(erc)),
            50,
            "remaining revenue is stranded after claims are deleted"
        );
        assertFalse(erc.LockedForDistribution(), "owner can only unlock by skipping");
    }

    function test_H2BoundaryL03_PartialDeliveryAfterRebaseAllocatesLossByOrder()
        public
    {
        PartialDeliveryRevenue revenue = new PartialDeliveryRevenue();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue));
        revenue.transfer(address(erc), 300);

        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "early holder paid in full");

        revenue.rebaseDown(address(erc), 150);
        revenue.setPartialDelivery(true);

        // Bob's transfer returns true despite delivering only the 50 tokens
        // left, and Carol receives zero. The epoch finalizes and erases both
        // remaining claims without a revert.
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(bob), 50, "middle holder gets only leftovers");
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(carol), 0, "last holder bears the rest");
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "partial transfers drain the remaining balance"
        );
        assertFalse(erc.LockedForDistribution(), "epoch finalizes despite loss");
    }

    function test_H2BoundaryL03_Control_NoRebasePaysEveryHolderInFull()
        public
    {
        TestERC20A revenue = new TestERC20A();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue));
        revenue.transfer(address(erc), 300);

        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(3);

        assertEq(revenue.balanceOf(alice), 100, "Alice paid in full");
        assertEq(revenue.balanceOf(bob), 100, "Bob paid in full");
        assertEq(revenue.balanceOf(carol), 100, "Carol paid in full");
        assertEq(revenue.balanceOf(address(erc)), 0, "epoch fully paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch finalizes");
    }
}