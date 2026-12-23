// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1FlowL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // equal honest holder
    address internal bob = makeAddr("bob"); // equal honest holder
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager"); // release recipient / attacker

    uint256 internal constant PERIOD = 5;
    uint256 internal constant ACCRUED = 1000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("account-a");

        address[] memory thresholds = new address[](1);
        thresholds[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(thresholds, amounts);
        require(revenue.transfer(address(nft), ACCRUED), "fund NFT revenue");

        address[] memory managed = new address[](1);
        managed[0] = address(nft);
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
        nft.transferFrom(address(this), address(erc), nft.AccountId());

        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function _releaseToManager() internal {
        erc.releaseManagedNFT(address(nft), manager);
        assertEq(nft.ownerOf(nft.AccountId()), manager, "recipient owns AccountId");
    }

    function _withdrawAsManager() internal {
        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        vm.prank(manager);
        nft.withdrawBalancesTo(tokens, manager);
    }

    function _finishEpoch() internal {
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertFalse(erc.LockedForDistribution(), "epoch completed");
    }

    function test_H1FlowL02_ReleaseTransfersAccruedRevenueToRecipient() public {
        assertEq(revenue.balanceOf(address(nft)), ACCRUED, "NFT holds accrued revenue");
        assertEq(revenue.balanceOf(address(erc)), 0, "ERC20 has not collected it");

        // The owner releases custody before the managed account is settled.
        _releaseToManager();
        _withdrawAsManager();

        assertEq(revenue.balanceOf(manager), ACCRUED, "recipient takes all accrued revenue");
        assertEq(revenue.balanceOf(address(nft)), 0, "NFT is emptied");
        assertEq(revenue.balanceOf(address(erc)), 0, "holders have no epoch balance");

        _finishEpoch();
        assertEq(revenue.balanceOf(alice), 0, "alice loses her 500-unit share");
        assertEq(revenue.balanceOf(bob), 0, "bob loses his 500-unit share");
    }

    function test_H1FlowL02_Control_CollectBeforeReleasePaysHolders() public {
        // Normal settlement first pulls the revenue into the distributable ERC20.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(revenue.balanceOf(address(erc)), ACCRUED, "ERC20 collected revenue");
        assertEq(revenue.balanceOf(address(nft)), 0, "NFT settled");

        _releaseToManager();
        _withdrawAsManager();
        assertEq(revenue.balanceOf(manager), 0, "recipient gets no accrued revenue");

        _finishEpoch();
        assertEq(revenue.balanceOf(alice), 500, "alice receives her share");
        assertEq(revenue.balanceOf(bob), 500, "bob receives his share");
        assertEq(revenue.balanceOf(address(erc)), 0, "epoch fully paid");
    }
}
