// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract H2AsymmetryL03Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant EPOCH_REVENUE = 200;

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
        revenue.transfer(address(erc), EPOCH_REVENUE);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _setToken(address token) internal {
        address[] memory tokens = new address[](1);
        tokens[0] = token;
        erc.setDistributableERC20s(tokens);
    }

    function _setTokens(address first, address second) internal {
        address[] memory tokens = new address[](2);
        tokens[0] = first;
        tokens[1] = second;
        erc.setDistributableERC20s(tokens);
    }

    function test_H2AsymmetryL03_ZeroEntitlementSelfPayoutStillReverts() public {
        // The ERC20 holds none of its own shares, so the self-entry
        // entitlement is exactly zero. The payout still executes the token's
        // own transfer and trips the distribution lock.
        _setToken(address(erc));
        assertEq(erc.balanceOf(address(erc)), 0, "self balance is zero");
        uint256 lastDistribution = erc.LastDistribution();

        vm.prank(keeper);
        vm.expectRevert(bytes("distribution in progress"));
        erc.distributeToAllHolders();

        // The revert rolls back the epoch start, so this is not a persistent
        // transfer lock: distribution itself simply cannot complete.
        assertFalse(erc.LockedForDistribution(), "failed start rolled back");
        assertEq(
            erc.LastDistribution(),
            lastDistribution,
            "epoch was never started"
        );
    }

    function test_H2AsymmetryL03_SelfTokenEntryBlocksRevenueAndSupplyChanges()
        public
    {
        // The self entry is included in a list with a healthy revenue token.
        _setTokens(address(revenue), address(erc));
        uint256 lastDistribution = erc.LastDistribution();

        // Alice's healthy 100-unit payout executes first, then the zero-value
        // self payout reverts and rolls the whole batch back.
        vm.prank(keeper);
        vm.expectRevert(bytes("distribution in progress"));
        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 0, "alice receives nothing");
        assertEq(revenue.balanceOf(bob), 0, "bob receives nothing");
        assertEq(
            revenue.balanceOf(address(erc)),
            EPOCH_REVENUE,
            "revenue stays in the contract"
        );
        assertFalse(erc.LockedForDistribution(), "lock rolled back");
        assertEq(erc.LastDistribution(), lastDistribution, "epoch not started");

        // A later identical attempt fails the same way while the self entry
        // remains in the configured list.
        vm.prank(keeper);
        vm.expectRevert(bytes("distribution in progress"));
        erc.distribute(2);

        // Because the min period elapsed without a completed distribution,
        // mint and burn stay blocked by _beforeMintOrBurn.
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mint(alice, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        // Ordinary approved-holder transfers still work once the revert has
        // rolled the lock back; the impact is distribution and supply-change
        // liveness, not a permanent transfer freeze.
        vm.prank(alice);
        erc.transfer(bob, 1);
        assertEq(erc.balanceOf(bob), 101, "ordinary transfer remains live");
    }

    function test_H2AsymmetryL03_Control_NoSelfEntryDistributionCompletes()
        public
    {
        // The same healthy revenue list without the self entry pays both
        // holders and finalizes the epoch, after which supply changes resume.
        _setToken(address(revenue));

        vm.prank(keeper);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(revenue.balanceOf(bob), 100, "bob paid in full");
        assertEq(revenue.balanceOf(address(erc)), 0, "epoch fully paid");
        assertFalse(erc.LockedForDistribution(), "epoch finalized");
        assertEq(erc.LastDistribution(), block.number, "epoch timestamp set");

        erc.mint(alice, 1);
        assertEq(erc.balanceOf(alice), 101, "mint works after distribution");
    }
}