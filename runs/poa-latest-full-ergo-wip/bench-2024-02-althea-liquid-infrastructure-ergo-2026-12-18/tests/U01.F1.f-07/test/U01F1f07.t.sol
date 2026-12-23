// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice A revenue token whose operator can pause all payouts, as with a
/// pausable production ERC20. It is external to the LiquidInfrastructure code.
contract PausableRevenueToken is TestERC20A {
    bool public paused;

    function setPaused(bool value) external {
        paused = value;
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        require(!paused, "revenue token paused");
        return super.transfer(to, amount);
    }
}

contract U01F1f07Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal goodRevenue;
    PausableRevenueToken internal pausableRevenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant ENTITLEMENT = 100;

    function setUp() public {
        goodRevenue = new TestERC20A();
        pausableRevenue = new PausableRevenueToken();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](2);
        distributable[0] = address(goodRevenue);
        distributable[1] = address(pausableRevenue);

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
        goodRevenue.transfer(address(erc), 2 * ENTITLEMENT);
        pausableRevenue.transfer(address(erc), 2 * ENTITLEMENT);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_U01F1f07_RevertingRevenueTokenRollsBackBatchAndFreezesEpoch()
        public
    {
        // Start the epoch and pay Alice's full two-token entitlement.
        erc.distribute(1);
        assertEq(goodRevenue.balanceOf(alice), ENTITLEMENT);
        assertEq(pausableRevenue.balanceOf(alice), ENTITLEMENT);
        assertTrue(erc.LockedForDistribution(), "epoch awaits Bob");

        // One token now reverts. In Bob's payout loop the good token transfer
        // executes first, then the pausable token reverts the entire call.
        pausableRevenue.setPaused(true);
        uint256 bobGoodBefore = goodRevenue.balanceOf(bob);
        vm.expectRevert("revenue token paused");
        erc.distribute(1);

        assertEq(
            goodRevenue.balanceOf(bob),
            bobGoodBefore,
            "good-token payout rolled back with failing token"
        );
        assertEq(pausableRevenue.balanceOf(bob), 0, "Bob remains unpaid");
        assertTrue(erc.LockedForDistribution(), "distribution stays locked");
        assertEq(
            goodRevenue.balanceOf(address(erc)),
            ENTITLEMENT,
            "Bob's good-token payout remains in the contract"
        );

        // Until the token list or recipient set changes, the failed recipient
        // also keeps every holder's LIQ transfer, burn and owner mint locked.
        vm.prank(alice);
        vm.expectRevert("distribution in progress");
        erc.transfer(bob, 1);

        vm.prank(alice);
        vm.expectRevert("distribution in progress");
        erc.burn(1);

        vm.expectRevert("distribution in progress");
        erc.mint(alice, 1);
    }

    function test_U01F1f07_Control_BothTokensPayAndEpochFinalizes() public {
        erc.distribute(2);

        assertEq(goodRevenue.balanceOf(alice), ENTITLEMENT);
        assertEq(goodRevenue.balanceOf(bob), ENTITLEMENT);
        assertEq(pausableRevenue.balanceOf(alice), ENTITLEMENT);
        assertEq(pausableRevenue.balanceOf(bob), ENTITLEMENT);
        assertEq(goodRevenue.balanceOf(address(erc)), 0);
        assertEq(pausableRevenue.balanceOf(address(erc)), 0);
        assertFalse(erc.LockedForDistribution(), "normal epoch finalized");
        assertEq(erc.LastDistribution(), block.number);
    }
}