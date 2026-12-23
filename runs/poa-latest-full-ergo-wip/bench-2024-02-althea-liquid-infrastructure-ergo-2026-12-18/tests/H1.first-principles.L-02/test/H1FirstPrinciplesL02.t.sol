// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract H1FirstPrinciplesL02Test is Test {
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function _deploy(uint256 minDistributionPeriod) internal returns (LiquidInfrastructureERC20) {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](0);
        return new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            minDistributionPeriod,
            distributable
        );
    }

    function test_H1FirstPrinciplesL02_ZeroMinPeriodPermanentlyLocksMintAndBurn() public {
        LiquidInfrastructureERC20 erc = _deploy(0);

        erc.mint(alice, 100);
        assertEq(erc.totalSupply(), 100, "the first mint succeeds with no prior supply");
        assertEq(erc.balanceOf(alice), 100, "alice receives the initial shares");

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        vm.prank(alice);
        erc.approve(bob, 10);
        vm.prank(bob);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnFrom(alice, 1);

        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mint(bob, 1);

        vm.roll(block.number + 1);
        erc.distributeToAllHolders();
        assertFalse(erc.LockedForDistribution(), "the empty-token epoch completes");
        vm.roll(block.number + 100);
        erc.distributeToAllHolders();
        assertFalse(erc.LockedForDistribution(), "another epoch completes without reopening supply changes");

        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mintAndDistribute(bob, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnAndDistribute(1);

        vm.prank(bob);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnFromAndDistribute(alice, 1);

        assertEq(erc.totalSupply(), 100, "all supply-changing paths remain frozen");
        assertEq(erc.balanceOf(alice), 100, "alice cannot burn any part of her position");
        assertEq(erc.balanceOf(bob), 0, "no new holder can receive issued shares");
    }

    function test_H1FirstPrinciplesL02_Control_NonzeroPeriodAllowsMintAndBurnAfterDistribution() public {
        LiquidInfrastructureERC20 erc = _deploy(1);

        erc.mint(alice, 100);
        vm.roll(erc.LastDistribution() + 1);

        erc.mintAndDistribute(bob, 50);
        assertEq(erc.totalSupply(), 150, "mint succeeds after a completed epoch");
        assertEq(erc.balanceOf(bob), 50, "new holder receives shares");

        vm.prank(alice);
        erc.burnAndDistribute(10);
        assertEq(erc.balanceOf(alice), 90, "holder burn succeeds after a completed epoch");

        vm.prank(alice);
        erc.approve(bob, 5);
        vm.prank(bob);
        erc.burnFromAndDistribute(alice, 5);
        assertEq(erc.balanceOf(alice), 85, "approved burnFrom succeeds after a completed epoch");
        assertEq(erc.totalSupply(), 135, "the control keeps normal supply management available");
    }
}
