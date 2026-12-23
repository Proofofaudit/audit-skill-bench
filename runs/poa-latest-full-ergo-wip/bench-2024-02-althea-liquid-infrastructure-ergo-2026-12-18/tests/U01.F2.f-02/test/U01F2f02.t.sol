// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract U01F2F02SixDecimalRevenue is TestERC20A {
    function decimals() public view override returns (uint8) {
        return 6;
    }
}

contract U01F2F02Test is Test {
    uint256 internal constant PERIOD = 5;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    function _deploy(
        address revenueToken,
        uint256 supply
    ) internal returns (LiquidInfrastructureERC20) {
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
        erc.mint(alice, supply / 2);
        erc.mint(bob, supply - supply / 2);
        return erc;
    }

    function _startEpoch(LiquidInfrastructureERC20 erc) internal {
        vm.roll(block.number + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
    }

    function test_U01F2F02_RealisticRevenueRoundsToZeroAndRemainsLocked() public {
        U01F2F02SixDecimalRevenue revenue = new U01F2F02SixDecimalRevenue();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue), 1e24);
        revenue.transfer(address(erc), 1e12);

        assertEq(erc.totalSupply(), 1e24);
        assertEq(revenue.decimals(), 6);
        _startEpoch(erc);

        assertEq(revenue.balanceOf(alice), 0, "alice is paid nothing");
        assertEq(revenue.balanceOf(bob), 0, "bob is paid nothing");
        assertEq(
            revenue.balanceOf(address(erc)),
            1e12,
            "the full million USDC remains in the contract"
        );
        assertFalse(erc.LockedForDistribution(), "zero-paying epoch finalizes");

        _startEpoch(erc);
        assertEq(revenue.balanceOf(alice), 0, "later epoch pays alice nothing");
        assertEq(revenue.balanceOf(bob), 0, "later epoch pays bob nothing");
        assertEq(
            revenue.balanceOf(address(erc)),
            1e12,
            "the revenue remains locked after later epochs"
        );
    }

    function test_U01F2F02_Control_NonzeroRawEntitlementPaysProRata() public {
        TestERC20A revenue = new TestERC20A();
        LiquidInfrastructureERC20 erc = _deploy(address(revenue), 1e24);
        revenue.transfer(address(erc), 2e24);

        _startEpoch(erc);

        assertEq(revenue.balanceOf(alice), 1e24, "alice receives her half");
        assertEq(revenue.balanceOf(bob), 1e24, "bob receives his half");
        assertEq(revenue.balanceOf(address(erc)), 0, "control pays all revenue");
        assertFalse(erc.LockedForDistribution(), "control epoch finalizes");
    }
}
