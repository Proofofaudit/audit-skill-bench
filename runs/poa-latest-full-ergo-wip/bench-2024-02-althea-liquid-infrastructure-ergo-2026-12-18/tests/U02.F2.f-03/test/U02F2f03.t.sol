// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice U02.F2.f-03 independently confirms that burn(0) appends the zero
///         address to holders. Once the owner allowlists address(0), the
///         standard ERC20 payout to zero reverts and freezes distribution.
///         Same holder-registration root cause and one guard fix as
///         H1.asymmetry.L-01 / H1.asymmetry.L-02.
contract U02F2f03Test is Test {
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

        erc.mint(alice, 200);
    }

    function _fundAndRoll() internal {
        require(revenue.transfer(address(erc), 200), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_U02F2f03_BurnZeroAppendsZeroAddressAndBlocksLaterPayout()
        public
    {
        // burn(0) leaves alice's balance unchanged, so every call sees
        // balanceOf(address(0)) == 0 and appends another zero entry.
        vm.startPrank(alice);
        erc.burn(0);
        erc.burn(0);
        vm.stopPrank();

        // Bob enters after the zero entries and is the later real holder. A
        // transfer is used because a mint's _afterTokenTransfer(from == 0)
        // would remove the zero entries again.
        vm.prank(alice);
        erc.transfer(bob, 100);
        // approveHolder has no zero-address guard.
        erc.approveHolder(address(0));
        _fundAndRoll();

        vm.prank(keeper);
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 100, "first real holder is paid");

        // The next entry is the allowlisted zero address. OZ ERC20 rejects
        // transfers to zero, so the cursor cannot pass it and bob is unpaid.
        vm.prank(keeper);
        vm.expectRevert();
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "zero entry blocks completion");
        assertEq(revenue.balanceOf(bob), 0, "later holder receives nothing");

        vm.prank(bob);
        vm.expectRevert(bytes("distribution in progress"));
        erc.transfer(alice, 1);
    }

    function test_U02F2f03_Control_NoZeroEntriesEpochCompletes() public {
        vm.prank(alice);
        erc.transfer(bob, 100);
        _fundAndRoll();

        vm.prank(keeper);
        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 100, "alice paid once");
        assertEq(revenue.balanceOf(bob), 100, "bob paid once");
        assertEq(revenue.balanceOf(address(erc)), 0, "only real balance paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}