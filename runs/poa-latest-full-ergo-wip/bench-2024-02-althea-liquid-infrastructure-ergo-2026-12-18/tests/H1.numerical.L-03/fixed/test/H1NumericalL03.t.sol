// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice Revenue token that returns false instead of reverting when the
/// payer has insufficient balance, as permitted by ERC20.
contract FalseReturnRevenue is ERC20 {
    constructor() ERC20("False Return Revenue", "FRR") {
        _mint(msg.sender, 1000000 ether);
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        if (balanceOf(msg.sender) < amount) {
            return false;
        }
        _transfer(msg.sender, to, amount);
        return true;
    }
}

contract H1NumericalL03Test is Test {
    address internal alice = makeAddr("alice"); // early holder
    address internal bob = makeAddr("bob"); // later holder with the same balance
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;

    LiquidInfrastructureERC20 internal erc;

    function _deploy(address revenue) internal {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = revenue;

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        erc.mint(alice, 1);
        erc.mint(bob, 1);
        require(IERC20(revenue).transfer(address(erc), 100), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _tokenList(address token, uint256 count)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            tokens[i] = token;
        }
    }

    function test_H1NumericalL03_RevertingTokenOverpaysFirstHolderAndStrandsSecond()
        public
    {
        TestERC20A revenue = new TestERC20A();
        _deploy(address(revenue));

        // The setter accepts the duplicate list without any uniqueness check.
        erc.setDistributableERC20s(_tokenList(address(revenue), 2));

        // _beginDistribution stores entitlement 100 / 2 = 50 for index 0 and
        // 50 again for index 1, although both entries use one 100-unit balance.
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(
            revenue.balanceOf(alice),
            100,
            "early holder is paid both indexes from one balance"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "duplicate indexes drain the single real balance"
        );

        // Bob's first 50-unit payout reverts with the standard ERC20, so the
        // cursor cannot reach the end and LockedForDistribution stays set.
        vm.prank(keeper);
        vm.expectRevert();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "epoch remains locked on bob");
        assertEq(revenue.balanceOf(bob), 0, "later holder is unpaid");
    }

    function test_H1NumericalL03_FalseReturningTokenCompletesWithSecondHolderUnpaid()
        public
    {
        FalseReturnRevenue revenue = new FalseReturnRevenue();
        _deploy(address(revenue));
        erc.setDistributableERC20s(_tokenList(address(revenue), 2));

        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "early holder is paid twice");

        vm.prank(keeper);
        erc.distribute(1);

        // The false returns leave zero receipts and let the epoch finish.
        assertEq(revenue.balanceOf(bob), 0, "later holder loses his share");
        assertFalse(erc.LockedForDistribution(), "epoch ends with bob unpaid");
    }

    function test_H1NumericalL03_Control_UniqueTokenEntryPaysEachHolderOnce()
        public
    {
        TestERC20A revenue = new TestERC20A();
        _deploy(address(revenue));
        erc.setDistributableERC20s(_tokenList(address(revenue), 1));

        vm.prank(keeper);
        erc.distribute(1);
        vm.prank(keeper);
        erc.distribute(1);

        assertEq(revenue.balanceOf(alice), 50, "alice is paid once");
        assertEq(revenue.balanceOf(bob), 50, "bob keeps his share");
        assertEq(revenue.balanceOf(address(erc)), 0, "balance is fully paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}