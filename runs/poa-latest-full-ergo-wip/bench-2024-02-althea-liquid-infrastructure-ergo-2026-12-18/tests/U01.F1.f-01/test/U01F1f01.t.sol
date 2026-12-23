// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice USDC-style revenue token used to exercise raw-unit accounting.
contract SixDecimalRevenue is TestERC20A {
    function decimals() public pure override returns (uint8) {
        return 6;
    }
}

contract U01F1f01Test is Test {
    uint256 internal constant PERIOD = 5;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    function _deploy(address revenueToken)
        internal
        returns (LiquidInfrastructureERC20)
    {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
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
        erc.mint(alice, 500_000 ether);
        erc.mint(bob, 500_000 ether);
        return erc;
    }

    function test_U01F1f01_RawUnitFloorZeroesSixDecimalRevenueAndStrandsIt()
        public
    {
        SixDecimalRevenue revenue = new SixDecimalRevenue();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue));

        assertEq(erc.totalSupply(), 1e24, "share supply is 1e24 raw units");
        assertEq(revenue.decimals(), 6, "revenue uses USDC-style decimals");

        // One million USDC is only 1e12 raw units, below the raw share supply.
        revenue.transfer(address(erc), 1_000_000e6);
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);

        // balance / supply truncates to zero, so both payouts are zero even
        // though the permissionless caller finalizes the epoch.
        assertEq(revenue.balanceOf(alice), 0, "Alice receives no revenue");
        assertEq(revenue.balanceOf(bob), 0, "Bob receives no revenue");
        assertEq(
            revenue.balanceOf(address(erc)),
            1_000_000e6,
            "the full million USDC remains in the ERC20"
        );
        assertFalse(erc.LockedForDistribution(), "zero-payout epoch finalizes");

        // A fresh epoch snapshots the same balance against the same supply
        // and truncates to zero again; there is no holder payout path.
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 0, "later epoch still pays Alice zero");
        assertEq(revenue.balanceOf(bob), 0, "later epoch still pays Bob zero");
        assertEq(
            revenue.balanceOf(address(erc)),
            1_000_000e6,
            "the revenue remains stranded after another epoch"
        );
    }

    function test_U01F1f01_Control_RawBalanceAtLeastSupplyPaysProRata()
        public
    {
        TestERC20A revenue = new TestERC20A();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue));

        // With raw revenue above raw share supply, the same formula yields a
        // nonzero per-unit entitlement and both equal holders are paid.
        revenue.transfer(address(erc), 2_000_000 ether);
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);

        assertEq(
            revenue.balanceOf(alice),
            1_000_000 ether,
            "Alice receives her pro-rata half"
        );
        assertEq(
            revenue.balanceOf(bob),
            1_000_000 ether,
            "Bob receives his pro-rata half"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "nonzero exact entitlement leaves no remainder"
        );
        assertFalse(erc.LockedForDistribution(), "control epoch finalizes");
    }
}
