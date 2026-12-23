// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract U01F1f04Test is Test {
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function _deploy(uint256 period) internal returns (LiquidInfrastructureERC20) {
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
            period,
            distributable
        );
    }

    function test_U01F1f04_ZeroPeriodPermanentlyBlocksMintAndBurn() public {
        LiquidInfrastructureERC20 erc = _deploy(0);

        // The initial mint is the sole exception: both supply and holders are empty.
        erc.mint(alice, 100);
        assertEq(erc.totalSupply(), 100);
        assertEq(erc.balanceOf(alice), 100);

        vm.roll(block.number + 1);
        erc.distributeToAllHolders();
        assertEq(erc.LastDistribution(), block.number);
        assertFalse(erc.LockedForDistribution());

        // Completing the epoch writes the current block as LastDistribution,
        // but elapsed >= 0 is still true, so every supply-changing route reverts.
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mint(bob, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        vm.prank(alice);
        erc.approve(bob, 1);
        vm.prank(bob);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnFrom(alice, 1);

        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mintAndDistribute(bob, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnAndDistribute(1);

        vm.prank(bob);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnFromAndDistribute(alice, 1);

        // Time does not reopen the gate; another completed epoch has the same result.
        vm.roll(block.number + 100);
        erc.distributeToAllHolders();
        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        assertEq(erc.totalSupply(), 100, "supply is permanently frozen");
        assertEq(erc.balanceOf(alice), 100, "alice cannot burn any shares");
        assertEq(erc.balanceOf(bob), 0, "new supply cannot be issued");
    }

    function test_U01F1f04_Control_NonzeroPeriodAllowsSupplyChanges() public {
        LiquidInfrastructureERC20 erc = _deploy(1);
        erc.mint(alice, 100);

        vm.roll(block.number + 1);
        erc.mintAndDistribute(bob, 50);
        assertEq(erc.balanceOf(bob), 50, "mint works after a nonzero period");

        vm.prank(alice);
        erc.burnAndDistribute(10);
        assertEq(erc.balanceOf(alice), 90, "burn works after a completed epoch");

        vm.prank(alice);
        erc.approve(bob, 5);
        vm.prank(bob);
        erc.burnFromAndDistribute(alice, 5);
        assertEq(erc.balanceOf(alice), 85, "approved burnFrom works");
        assertEq(erc.totalSupply(), 135, "normal supply management remains available");
    }
}
