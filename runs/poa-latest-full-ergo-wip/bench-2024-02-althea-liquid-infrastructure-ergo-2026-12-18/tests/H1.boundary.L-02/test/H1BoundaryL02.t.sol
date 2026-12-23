// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";
import "contracts/AuditMocks.sol";

contract H1BoundaryL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    NoReturnERC20 internal noReturn;
    TestERC20A internal normalRevenue;

    address internal alice = makeAddr("alice"); // honest holder
    address internal bob = makeAddr("bob"); // honest holder

    uint256 internal constant PERIOD = 5;

    function _deploy(address revenueToken) internal {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = revenueToken;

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
    }

    function setUp() public {
        noReturn = new NoReturnERC20();
        normalRevenue = new TestERC20A();
        _deploy(address(noReturn));
    }

    function test_H1BoundaryL02_NoReturnTransferSucceedsWithEmptyReturndata() public {
        // The token itself is healthy: its transfer executes and moves balance.
        (bool ok, bytes memory data) = address(noReturn).call(
            abi.encodeWithSelector(IERC20.transfer.selector, alice, 1)
        );
        assertTrue(ok, "no-return transfer executes successfully");
        assertEq(data.length, 0, "successful transfer returns no boolean");
        assertEq(noReturn.balanceOf(alice), 1, "balance moved despite no return data");
    }

    function test_H1BoundaryL02_NoReturnRevenueTokenBlocksEpochAndStrandsBalance() public {
        noReturn.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
        uint256 lastDistribution = erc.LastDistribution();

        // The typed IERC20.transfer call cannot ABI-decode a bool from empty
        // returndata, so the whole distribute call reverts. The revert also
        // rolls back _beginDistribution, so no epoch lock is left behind.
        vm.expectRevert();
        erc.distribute(2);

        assertFalse(erc.LockedForDistribution(), "epoch never started, lock rolled back");
        assertEq(erc.LastDistribution(), lastDistribution, "epoch did not finish");
        assertEq(noReturn.balanceOf(address(erc)), 200, "revenue still in contract");

        // Share transfers are not frozen: the lock is false, but minting and
        // burning stay blocked because the distribution period is due and the
        // mandatory distribution can never complete with this token listed.
        vm.prank(alice);
        erc.transfer(bob, 1);
        assertEq(erc.balanceOf(bob), 101, "share transfer still works");

        vm.expectRevert("must distribute before minting or burning");
        erc.mint(alice, 1);

        vm.prank(alice);
        vm.expectRevert("must distribute before minting or burning");
        erc.burn(1);

        // The owner can restore mint/burn by replacing the live token list and
        // completing an epoch in another token, but the no-return token balance
        // has no distribution or sweep path and stays in the contract forever.
        address[] memory replacement = new address[](1);
        replacement[0] = address(normalRevenue);
        erc.setDistributableERC20s(replacement);
        normalRevenue.transfer(address(erc), 200);
        erc.distribute(2);

        assertFalse(erc.LockedForDistribution(), "alternate epoch completes");
        assertEq(normalRevenue.balanceOf(alice), 99, "alice paid in alternate token");
        assertEq(normalRevenue.balanceOf(bob), 101, "bob paid in alternate token");
        assertEq(
            noReturn.balanceOf(address(erc)),
            200,
            "no-return token balance stranded with no payout path"
        );
        assertEq(noReturn.balanceOf(alice), 0, "alice never received no-return revenue");
        assertEq(noReturn.balanceOf(bob), 0, "bob never received no-return revenue");

        // Minting and burning work again once the bad token is no longer listed.
        erc.mint(alice, 1);
        assertEq(erc.balanceOf(alice), 100, "mint restored after replacement epoch");
    }

    function test_H1BoundaryL02_MidEpochNoReturnListChangeFreezesTransfers() public {
        // Start an epoch with a healthy token and persist the lock + cursor.
        _deploy(address(normalRevenue));
        normalRevenue.transfer(address(erc), 200);
        noReturn.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "epoch started and locked");
        assertEq(normalRevenue.balanceOf(alice), 100, "first holder paid");

        // An owner replacing the list with a no-return revenue token mid-epoch
        // makes the next batch revert. This time the lock and cursor were
        // already stored, so the revert leaves the epoch stuck.
        address[] memory replacement = new address[](1);
        replacement[0] = address(noReturn);
        erc.setDistributableERC20s(replacement);

        vm.expectRevert();
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "stuck epoch keeps lock");
        vm.prank(bob);
        vm.expectRevert("distribution in progress");
        erc.transfer(alice, 1);
        vm.expectRevert("distribution in progress");
        erc.mint(bob, 1);

        // The owner can recover liveness only by replacing the token again.
        replacement[0] = address(normalRevenue);
        erc.setDistributableERC20s(replacement);
        erc.distribute(1);

        assertFalse(erc.LockedForDistribution(), "epoch finishes after repair");
        assertEq(normalRevenue.balanceOf(bob), 100, "second holder paid");
        assertEq(noReturn.balanceOf(address(erc)), 200, "no-return balance still stranded");
    }

    function test_H1BoundaryL02_Control_StandardReturnTokenDistributes() public {
        _deploy(address(normalRevenue));
        normalRevenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(2);

        assertEq(normalRevenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(normalRevenue.balanceOf(bob), 100, "bob paid in full");
        assertFalse(erc.LockedForDistribution(), "epoch finalized after full payout");
        assertEq(normalRevenue.balanceOf(address(erc)), 0, "epoch fully paid");
    }
}