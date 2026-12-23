// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract U01F4f01Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // honest holder
    address internal bob = makeAddr("bob"); // honest holder
    address internal mallory = makeAddr("mallory"); // owner-chosen mint recipient

    uint256 internal constant PERIOD = 5;
    uint256 internal constant EPOCH_REVENUE = 8_000_000 ether;

    function setUp() public {
        revenue = new TestERC20A();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = mallory;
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
    }

    function test_U01F4f01_UnboundedOwnerMintDilutesExistingHolders() public {
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        assertEq(erc.totalSupply(), 200, "honest holders own the whole supply");

        // No cap, rate limit or timelock bounds the owner's mint amount.
        erc.mint(mallory, 1_000_000);
        assertEq(erc.totalSupply(), 1_000_200, "mint adds the full arbitrary amount");

        // The second entry point accepts another arbitrary amount after distributing.
        vm.roll(erc.LastDistribution() + PERIOD);
        erc.mintAndDistribute(mallory, 7_000_000);
        assertEq(erc.totalSupply(), 8_000_200, "mintAndDistribute adds the full amount");
        assertEq(erc.balanceOf(mallory), 8_000_000, "owner-chosen recipient holds the new supply");

        // In the next epoch the same revenue is split over the owner-inflated supply.
        require(revenue.transfer(address(erc), EPOCH_REVENUE), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
        erc.distribute(3);
        assertFalse(erc.LockedForDistribution(), "epoch completed");

        uint256 malloryRevenue = revenue.balanceOf(mallory);
        uint256 aliceRevenue = revenue.balanceOf(alice);
        uint256 bobRevenue = revenue.balanceOf(bob);

        assertGt(malloryRevenue, 7_999_000 ether, "owner-chosen recipient captures the epoch");
        assertLt(aliceRevenue, 101 ether, "alice is diluted to dust");
        assertLt(bobRevenue, 101 ether, "bob is diluted to dust");
        assertGt(malloryRevenue, aliceRevenue + bobRevenue, "new supply takes the honest share");
    }

    function test_U01F4f01_Control_NoExtraMintPaysHoldersProRata() public {
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        require(revenue.transfer(address(erc), EPOCH_REVENUE), "fund epoch");

        vm.roll(erc.LastDistribution() + PERIOD);
        erc.distribute(2);
        assertFalse(erc.LockedForDistribution(), "epoch completed");

        assertEq(revenue.balanceOf(alice), 4_000_000 ether, "alice keeps half");
        assertEq(revenue.balanceOf(bob), 4_000_000 ether, "bob keeps half");
        assertEq(revenue.balanceOf(mallory), 0, "no owner mint in the control");
    }
}
