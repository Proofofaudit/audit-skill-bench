// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice Models a revenue token that rejects zero-amount transfers. The
/// LiquidInfrastructureERC20 payout loop must not depend on every configured
/// token accepting a zero-value transfer.
contract ZeroAmountRevertingRevenue is TestERC20A {
    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        require(amount > 0, "zero amount");
        return super.transfer(to, amount);
    }
}

contract H2AsymmetryL01Test is Test {
    LiquidInfrastructureERC20 internal erc;
    ZeroAmountRevertingRevenue internal revenue;

    address internal alice = makeAddr("alice"); // honest funded holder
    address internal zeroA = makeAddr("zeroA"); // approved, zero balance
    address internal zeroB = makeAddr("zeroB"); // second approved, zero balance
    address internal mallory = makeAddr("mallory"); // no shares or allowance

    uint256 internal constant PERIOD = 5;

    function setUp() public {
        revenue = new ZeroAmountRevertingRevenue();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = zeroA;
        approved[2] = zeroB;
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
    }

    function _registerZeroBalance(address account) internal {
        // A zero-value transferFrom spends no allowance, but the receiver is
        // appended because its pre-transfer share balance is zero.
        vm.prank(mallory);
        erc.transferFrom(alice, account, 0);
        assertEq(erc.balanceOf(account), 0, "registered account stays at zero");
    }

    function _fundEpoch() internal {
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_H2AsymmetryL01_ZeroBalanceEntryZeroTransferRevertFreezesEpoch()
        public
    {
        _registerZeroBalance(zeroA);
        _fundEpoch();

        // The first batch pays the real holder and leaves the epoch locked.
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 200, "honest holder paid first");
        assertTrue(erc.LockedForDistribution(), "epoch remains locked");

        // The next batch reaches zeroA's zero-balance entry. The payout amount
        // is zero, but distribute still calls the token and the revert rolls
        // back the whole batch after the lock was set.
        vm.expectRevert(bytes("zero amount"));
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "zero transfer keeps epoch locked");
        assertEq(revenue.balanceOf(address(erc)), 0, "epoch balance accounted");

        // While locked, holder exits and supply changes are frozen.
        vm.prank(alice);
        vm.expectRevert(bytes("distribution in progress"));
        erc.transfer(zeroB, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("distribution in progress"));
        erc.burn(1);

        vm.expectRevert(bytes("distribution in progress"));
        erc.mint(alice, 1);

        // The owner workaround skips the zero-balance entry and restores
        // liveness, but it does not close the permissionless registration path.
        erc.disapproveHolder(zeroA);
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "workaround finalizes epoch");

        // A different approved zero-balance address recreates the same freeze
        // in the next epoch without holding shares or obtaining an allowance.
        _registerZeroBalance(zeroB);
        _fundEpoch();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "next epoch locked");

        vm.expectRevert(bytes("zero amount"));
        erc.distribute(2);
        assertTrue(
            erc.LockedForDistribution(),
            "new zero-balance entry freezes the next epoch"
        );
    }

    function test_H2AsymmetryL01_Control_NormalNonzeroPayoutsComplete() public {
        // Approved zero-balance addresses that were never sent a zero-value
        // transfer are not in the registry, so normal payouts are unaffected.
        address bob = makeAddr("bob");
        erc.approveHolder(bob);
        erc.mint(bob, 100);

        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        // Only funded holders are paid, and no zero-value transfer is made.
        erc.distribute(2);
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
        assertEq(revenue.balanceOf(alice), 100, "alice paid her entitlement");
        assertEq(revenue.balanceOf(bob), 100, "bob paid his entitlement");
        assertEq(revenue.balanceOf(address(erc)), 0, "epoch fully paid");
    }
}