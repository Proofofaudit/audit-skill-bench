// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice U02.F2.f-07: the accepted duplicate token list snapshots one real
///         revenue balance twice, overpays an early holder, and strands the
///         equal later holder. The same setter uniqueness guard as
///         H1.asymmetry.L-04 closes both leads.
contract U02F2f07Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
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

    function _distributable(uint256 count)
        internal
        view
        returns (address[] memory tokens)
    {
        tokens = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            tokens[i] = address(revenue);
        }
    }

    function test_U02F2f07_DuplicateEntriesOverpayEarlyHolderAndStrandLaterHolder()
        public
    {
        // setDistributableERC20s stores [A, A] without a uniqueness check.
        erc.setDistributableERC20s(_distributable(2));

        // Each entry snapshots the same 200-unit balance as a separate
        // entitlement. Alice collects both entitlements for her 100 shares.
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(
            revenue.balanceOf(alice),
            200,
            "early holder collects both duplicate entitlements"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "duplicate entitlements consume the one real balance"
        );

        // Bob has the same 100-share balance, but his equal payout now
        // reverts. The cursor cannot complete and the epoch remains locked.
        vm.prank(keeper);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "later payout reverts after duplicate overpayment");
        assertTrue(erc.LockedForDistribution(), "epoch remains locked on bob");
        assertEq(revenue.balanceOf(bob), 0, "later holder loses his payout");
    }

    function test_U02F2f07_Control_UniqueEntryPaysEachHolderOnce() public {
        erc.setDistributableERC20s(_distributable(1));

        vm.prank(keeper);
        erc.distribute(1);
        vm.prank(keeper);
        erc.distribute(1);

        assertEq(revenue.balanceOf(alice), 100, "alice paid once");
        assertEq(revenue.balanceOf(bob), 100, "bob paid once");
        assertEq(revenue.balanceOf(address(erc)), 0, "only real balance paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}
