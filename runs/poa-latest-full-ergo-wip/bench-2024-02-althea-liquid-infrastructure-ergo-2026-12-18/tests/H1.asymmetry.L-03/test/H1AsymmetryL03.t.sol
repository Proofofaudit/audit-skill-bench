// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";
import "contracts/TestERC20B.sol";
import "contracts/TestERC20C.sol";
import "contracts/AuditMocks.sol";

contract H1AsymmetryL03Test is Test {
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    uint256 internal constant PERIOD = 5;

    function _deploy(bool falseReturnA)
        internal
        returns (
            LiquidInfrastructureERC20 erc,
            IERC20 tokenA,
            IERC20 tokenB,
            IERC20 tokenC
        )
    {
        tokenA = falseReturnA
            ? IERC20(address(new FalseReturnERC20()))
            : IERC20(address(new TestERC20A()));
        tokenB = new TestERC20B();
        tokenC = new TestERC20C();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = _list(tokenA, tokenB);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        erc.mint(alice, 50);
        erc.mint(bob, 50);
        require(tokenA.transfer(address(erc), 100), "fund token A");
        require(tokenB.transfer(address(erc), 300), "fund token B");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _list(IERC20 first, IERC20 second)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](2);
        tokens[0] = address(first);
        tokens[1] = address(second);
    }

    function _list(
        IERC20 first,
        IERC20 second,
        IERC20 third
    )
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](3);
        tokens[0] = address(first);
        tokens[1] = address(second);
        tokens[2] = address(third);
    }

    function test_H1AsymmetryL03_ReorderWithFalseReturnTokenCausesPermanentLoss()
        public
    {
        (LiquidInfrastructureERC20 erc, IERC20 tokenA, IERC20 tokenB, )
            = _deploy(true);

        // The snapshot gives 1 token-A unit and 3 token-B units per share.
        // Alice is paid before the owner changes the live list.
        erc.distribute(1);
        assertEq(tokenA.balanceOf(alice), 50, "alice keeps pre-change A payout");
        assertEq(tokenB.balanceOf(alice), 150, "alice keeps pre-change B payout");
        assertEq(tokenA.balanceOf(address(erc)), 50, "A left for bob");
        assertEq(tokenB.balanceOf(address(erc)), 150, "B left for bob");

        // The setter is allowed during the active epoch. The old entitlement
        // slots now pay B with A's rate and A with B's rate.
        erc.setDistributableERC20s(_list(tokenB, tokenA));

        // An unrelated keeper continues the epoch; bob is the holder harmed.
        vm.prank(carol);
        erc.distribute(1);

        // Bob should receive 50 A and 150 B. Instead B is paid at A's old
        // rate, and the over-sized A transfer returns false. The epoch still
        // ends, making the shortfall and stranded balances permanent.
        assertEq(tokenA.balanceOf(bob), 0, "bob loses the entire A entitlement");
        assertEq(tokenB.balanceOf(bob), 50, "bob receives one third of B");
        assertEq(tokenA.balanceOf(address(erc)), 50, "A is stranded");
        assertEq(tokenB.balanceOf(address(erc)), 100, "underpaid B is stranded");
        assertFalse(erc.LockedForDistribution(), "epoch completes with bad accounting");
    }

    function test_H1AsymmetryL03_StandardTokenReorderRevertsAndLocksEpoch()
        public
    {
        (LiquidInfrastructureERC20 erc, IERC20 tokenA, IERC20 tokenB, )
            = _deploy(false);

        erc.distribute(1);
        erc.setDistributableERC20s(_list(tokenB, tokenA));

        vm.prank(bob);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "the mismatched A entitlement exceeds its balance");
        assertTrue(erc.LockedForDistribution(), "cursor cannot advance");
        assertEq(tokenA.balanceOf(bob), 0, "reverted payout transfers roll back");
        assertEq(tokenB.balanceOf(bob), 0, "reverted payout transfers roll back");

        vm.prank(bob);
        vm.expectRevert(bytes("distribution in progress"));
        erc.transfer(carol, 1);

        // Restoring the snapshot's order is the only way to resume; the lock
        // persists for as long as the live list differs from the snapshot.
        erc.setDistributableERC20s(_list(tokenA, tokenB));
        vm.prank(bob);
        erc.distribute(1);
        assertEq(tokenA.balanceOf(bob), 50, "restored order pays A");
        assertEq(tokenB.balanceOf(bob), 150, "restored order pays B");
        assertFalse(erc.LockedForDistribution(), "epoch can finish after restoration");
    }

    function test_H1AsymmetryL03_ExtendingListRevertsAndLocksEpoch() public {
        (LiquidInfrastructureERC20 erc, IERC20 tokenA, IERC20 tokenB, IERC20 tokenC)
            = _deploy(false);

        erc.distribute(1);
        erc.setDistributableERC20s(_list(tokenA, tokenB, tokenC));

        // The entitlement snapshot has only two entries, so index 2 is out of
        // bounds. The whole continuation reverts before updating the cursor.
        vm.prank(bob);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "third live token reads a missing snapshot entry");
        assertTrue(erc.LockedForDistribution(), "distribution remains locked");
        assertEq(tokenA.balanceOf(bob), 0, "no continuation payout was made");
        assertEq(tokenB.balanceOf(bob), 0, "no continuation payout was made");

        erc.setDistributableERC20s(_list(tokenA, tokenB));
        vm.prank(bob);
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "restoring length unblocks epoch");
    }

    function test_H1AsymmetryL03_Control_UnchangedListPaysSnapshotEntitlements()
        public
    {
        (LiquidInfrastructureERC20 erc, IERC20 tokenA, IERC20 tokenB, )
            = _deploy(false);

        erc.distribute(1);
        erc.distribute(1);

        assertEq(tokenA.balanceOf(alice), 50, "alice receives A entitlement");
        assertEq(tokenB.balanceOf(alice), 150, "alice receives B entitlement");
        assertEq(tokenA.balanceOf(bob), 50, "bob receives A entitlement");
        assertEq(tokenB.balanceOf(bob), 150, "bob receives B entitlement");
        assertEq(tokenA.balanceOf(address(erc)), 0, "all A distributed");
        assertEq(tokenB.balanceOf(address(erc)), 0, "all B distributed");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}
