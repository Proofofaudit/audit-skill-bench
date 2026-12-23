// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract SixDecimalRevenue is TestERC20A {
    function decimals() public view override returns (uint8) {
        return 6;
    }
}

contract H1EconomicL01Test is Test {
    uint256 internal constant PERIOD = 5;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal keeper = makeAddr("keeper");

    SixDecimalRevenue internal revenue6;
    LiquidInfrastructureERC20 internal erc;

    function _deploy(
        address revenueToken,
        address[] memory approved
    ) internal returns (LiquidInfrastructureERC20) {
        address[] memory managed = new address[](0);
        address[] memory distributable = new address[](1);
        distributable[0] = revenueToken;
        return
            new LiquidInfrastructureERC20(
                "Liquid Infrastructure",
                "LIQ",
                managed,
                approved,
                PERIOD,
                distributable
            );
    }

    function setUp() public {
        revenue6 = new SixDecimalRevenue();
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        erc = _deploy(address(revenue6), approved);

        // A normal 18-decimal share supply: 1,000,000 whole shares.
        erc.mint(alice, 500_000 ether);
        erc.mint(bob, 500_000 ether);
    }

    function test_H1EconomicL01_FloorZeroesRevenueAndStrandsRemainder() public {
        assertEq(erc.totalSupply(), 1e24, "share supply is 1e24 raw units");
        assertEq(revenue6.decimals(), 6, "revenue uses USDC-style decimals");

        // One million USDC is only 1e12 raw units, below the raw share supply.
        revenue6.transfer(address(erc), 1e12);
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);

        // balance / supply is zero, so the permissionless caller finalizes an
        // epoch that pays both holders nothing and deletes their entitlements.
        assertEq(revenue6.balanceOf(alice), 0, "alice receives nothing");
        assertEq(revenue6.balanceOf(bob), 0, "bob receives nothing");
        assertEq(
            revenue6.balanceOf(address(erc)),
            1e12,
            "the full million USDC stays in the ERC20"
        );
        assertFalse(erc.LockedForDistribution(), "epoch finalizes despite zero payouts");

        // Repeating the same snapshot cannot recover the stranded revenue.
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue6.balanceOf(alice), 0, "later epoch still pays alice zero");
        assertEq(revenue6.balanceOf(bob), 0, "later epoch still pays bob zero");
        assertEq(
            revenue6.balanceOf(address(erc)),
            1e12,
            "revenue remains permanently undistributable"
        );

        // The same floor also destroys nonzero-distribution remainders. Three
        // whole shares and 3 ether + 1 raw units pay only the floor component.
        TestERC20A revenue18 = new TestERC20A();
        address[] memory oneHolder = new address[](1);
        oneHolder[0] = carol;
        LiquidInfrastructureERC20 dustErc = _deploy(address(revenue18), oneHolder);
        dustErc.mint(carol, 3 ether);
        revenue18.transfer(address(dustErc), 3 ether + 1);

        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        dustErc.distribute(1);
        assertEq(
            revenue18.balanceOf(carol),
            3 ether,
            "floor-per-unit payout omits the remainder"
        );
        assertEq(
            revenue18.balanceOf(address(dustErc)),
            1,
            "one raw unit is left out of the paid entitlement"
        );
        assertFalse(dustErc.LockedForDistribution(), "dust epoch finalizes");

        // One raw unit is below the 3-ether raw supply, so the next epoch pays
        // zero and the remainder can never become a holder entitlement again.
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        dustErc.distribute(1);
        assertEq(
            revenue18.balanceOf(carol),
            3 ether,
            "next epoch pays no part of the remainder"
        );
        assertEq(
            revenue18.balanceOf(address(dustErc)),
            1,
            "remainder stays stranded after the next epoch"
        );
    }

    function test_H1EconomicL01_Control_SufficientRawBalancePaysProRata() public {
        TestERC20A revenue18 = new TestERC20A();
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        LiquidInfrastructureERC20 controlErc = _deploy(
            address(revenue18),
            approved
        );
        controlErc.mint(alice, 1_000_000 ether);
        controlErc.mint(bob, 1_000_000 ether);
        revenue18.transfer(address(controlErc), 2_000_000 ether);

        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        controlErc.distribute(2);

        assertEq(
            revenue18.balanceOf(alice),
            1_000_000 ether,
            "alice receives her pro-rata half"
        );
        assertEq(
            revenue18.balanceOf(bob),
            1_000_000 ether,
            "bob receives his pro-rata half"
        );
        assertEq(
            revenue18.balanceOf(address(controlErc)),
            0,
            "exact entitlement leaves no remainder"
        );
        assertFalse(controlErc.LockedForDistribution(), "control epoch finalizes");
    }
}