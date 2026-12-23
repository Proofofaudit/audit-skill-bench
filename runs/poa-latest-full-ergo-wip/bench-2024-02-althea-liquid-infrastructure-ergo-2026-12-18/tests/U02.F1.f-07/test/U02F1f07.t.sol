// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice U02.F1.f-07 independently confirms that a duplicate distributable
///         token entry snapshots one balance twice and overcommits payouts.
///         Same root cause and one setter fix as H1.asymmetry.L-04.
contract U02F1f07Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // processed first
    address internal bob = makeAddr("bob"); // processed later, equal balance
    address internal keeper = makeAddr("keeper");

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
        require(revenue.transfer(address(erc), 200), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _tokens(uint256 count)
        internal
        view
        returns (address[] memory tokens)
    {
        tokens = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            tokens[i] = address(revenue);
        }
    }

    function test_U02F1f07_DuplicateEntryOverpaysEarlyHolderAndStrandsLaterHolder()
        public
    {
        // The setter stores [A, A] unchanged. Each entry reads the same
        // 200-unit balance, so each entry gets a 1-per-share entitlement.
        erc.setDistributableERC20s(_tokens(2));

        vm.prank(keeper);
        erc.distribute(1);

        assertEq(
            revenue.balanceOf(alice),
            200,
            "early holder is paid twice from one 200-unit balance"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "duplicate entries exhaust the single real balance"
        );

        // Bob's equal 100-share claim is backed by tokens Alice already
        // received. His payout reverts, the cursor cannot finish, and the
        // distribution lock remains set.
        vm.prank(keeper);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "later payout reverts after duplicate overpayment");
        assertTrue(erc.LockedForDistribution(), "epoch stays locked on bob");
        assertEq(revenue.balanceOf(bob), 0, "later holder loses his payout");
    }

    function test_U02F1f07_Control_UniqueEntryPaysEachHolderOnce() public {
        erc.setDistributableERC20s(_tokens(1));

        vm.prank(keeper);
        erc.distribute(1);
        vm.prank(keeper);
        erc.distribute(1);

        assertEq(revenue.balanceOf(alice), 100, "early holder paid once");
        assertEq(revenue.balanceOf(bob), 100, "later holder paid once");
        assertEq(revenue.balanceOf(address(erc)), 0, "only real balance paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}