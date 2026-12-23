// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice A single setter guard rejects both the self-only list and the
/// mixed healthy-token/self list, closing the distribution lock path while
/// leaving ordinary revenue-token configuration operational.
contract H2AsymmetryL03FixTest is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant PERIOD = 5;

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
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_FixRejectsSelfOnlyAndMixedLists() public {
        address[] memory selfOnly = new address[](1);
        selfOnly[0] = address(erc);
        vm.expectRevert(bytes("self distributable token"));
        erc.setDistributableERC20s(selfOnly);

        address[] memory mixed = new address[](2);
        mixed[0] = address(revenue);
        mixed[1] = address(erc);
        vm.expectRevert(bytes("self distributable token"));
        erc.setDistributableERC20s(mixed);
    }

    function test_FixHealthyRevenueListStillDistributes() public {
        address[] memory healthy = new address[](1);
        healthy[0] = address(revenue);
        erc.setDistributableERC20s(healthy);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 100, "alice paid");
        assertEq(revenue.balanceOf(bob), 100, "bob paid");
        assertFalse(erc.LockedForDistribution(), "epoch finalized");
    }
}