// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract H1FirstPrinciplesL01Test is Test {
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant ALICE_SHARES = 50;
    uint256 internal constant BOB_SHARES = 50;
    uint256 internal constant EPOCH_REVENUE = 10_000;

    function _deploy() internal returns (LiquidInfrastructureERC20 erc, TestERC20A token) {
        token = new TestERC20A();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = address(token);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        erc.mint(alice, ALICE_SHARES);
        erc.mint(bob, BOB_SHARES);
        require(token.transfer(address(erc), EPOCH_REVENUE), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_H1FirstPrinciplesL01_KycRevocationMidEpochErasesSnapshot() public {
        (LiquidInfrastructureERC20 erc, TestERC20A token) = _deploy();

        // Alice's batch snapshots 1 revenue token per share for both holders.
        erc.distribute(1);
        assertEq(token.balanceOf(alice), 5000, "alice receives her half");
        assertEq(token.balanceOf(bob), 0, "bob has not been batched yet");
        assertTrue(erc.LockedForDistribution(), "epoch remains active");

        // Routine KYC revocation changes the live payout check after the
        // snapshot. The distribution lock prevents Bob from exiting first.
        erc.disapproveHolder(bob);
        vm.prank(bob);
        vm.expectRevert(bytes("distribution in progress"));
        erc.transfer(alice, 1);

        vm.prank(carol);
        erc.distribute(1);

        assertEq(token.balanceOf(bob), 0, "bob loses the snapshotted 5000 units");
        assertEq(token.balanceOf(address(erc)), 5000, "skipped payout stays behind");
        assertFalse(erc.LockedForDistribution(), "epoch finalizes without bob");

        // Restoring KYC does not restore the erased entitlement. The next
        // snapshot splits only the leftover, so Bob ends with 2500 instead of
        // the 5000 he would hold if the first snapshot had paid him.
        erc.approveHolder(bob);
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(carol);
        erc.distributeToAllHolders();

        assertEq(token.balanceOf(bob), 2500, "bob recovers only part next epoch");
        assertEq(token.balanceOf(alice), 7500, "alice captures the rest");
        assertEq(token.balanceOf(address(erc)), 0, "leftover has been redistributed");
    }

    function test_H1FirstPrinciplesL01_Control_ApprovalContinuityPaysBothHolders() public {
        (LiquidInfrastructureERC20 erc, TestERC20A token) = _deploy();

        erc.distribute(1);
        vm.prank(carol);
        erc.distribute(1);

        assertEq(token.balanceOf(alice), 5000, "alice receives her entitlement");
        assertEq(token.balanceOf(bob), 5000, "bob receives his entitlement");
        assertEq(token.balanceOf(address(erc)), 0, "epoch fully pays the snapshot");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}