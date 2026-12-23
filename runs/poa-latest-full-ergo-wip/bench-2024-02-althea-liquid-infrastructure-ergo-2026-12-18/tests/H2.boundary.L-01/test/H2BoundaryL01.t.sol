// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H2BoundaryL01Test is Test {
    uint256 internal constant SHARES = 500 ether;
    uint256 internal constant REVENUE = 1_000_000 ether;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    TestERC20A internal revenue;
    LiquidInfrastructureNFT internal nft;
    LiquidInfrastructureERC20 internal erc;

    function _deploy(uint256 minDistributionPeriod) internal {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("managed-account");

        // Revenue accrues in the real managed NFT before the epoch.
        address[] memory thresholds = new address[](1);
        thresholds[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(thresholds, amounts);
        revenue.transfer(address(nft), REVENUE);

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
            minDistributionPeriod,
            distributable
        );

        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));

        erc.mint(alice, SHARES);
        erc.mint(bob, SHARES);
    }

    function test_H2BoundaryL01_MaxMinPeriodPermanentlyLocksDistribution() public {
        _deploy(type(uint256).max);

        uint256 deployedAt = erc.LastDistribution();
        assertTrue(deployedAt > 0, "LastDistribution is the deployment block");
        assertEq(
            erc.MinDistributionPeriod(),
            type(uint256).max,
            "the constructor stores the unbounded period"
        );

        // Managed withdrawal is permissionless and still collects NFT revenue
        // into the ERC20's custody.
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "revenue sits in ERC20 custody"
        );
        assertEq(revenue.balanceOf(address(nft)), 0, "the NFT was drained");

        // At the largest reachable block, elapsed time is max - deployedAt,
        // which is still strictly below the stored period.
        vm.roll(type(uint256).max);
        assertLt(
            block.number - deployedAt,
            erc.MinDistributionPeriod(),
            "the minimum period can never elapse"
        );

        vm.prank(keeper);
        vm.expectRevert(bytes("MinDistributionPeriod not met"));
        erc.distributeToAllHolders();

        vm.prank(alice);
        vm.expectRevert(bytes("MinDistributionPeriod not met"));
        erc.distribute(1);

        assertEq(revenue.balanceOf(alice), 0, "alice receives no revenue");
        assertEq(revenue.balanceOf(bob), 0, "bob receives no revenue");
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "all collected revenue is permanently locked"
        );

        // The same false predicate leaves mint/burn enabled, so supply can
        // still move while distribution remains impossible.
        vm.prank(bob);
        erc.burn(SHARES);
        assertEq(erc.balanceOf(bob), 0, "bob can exit his shares");
        assertEq(erc.totalSupply(), SHARES, "alice is the remaining supply");

        vm.prank(alice);
        vm.expectRevert(bytes("MinDistributionPeriod not met"));
        erc.distributeToAllHolders();
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "the remaining holder still cannot be paid"
        );
    }

    function test_H2BoundaryL01_Control_NormalPeriodDistributesRevenue() public {
        _deploy(5);

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.roll(erc.LastDistribution() + 5);

        vm.prank(keeper);
        erc.distributeToAllHolders();

        assertEq(
            revenue.balanceOf(alice),
            REVENUE / 2,
            "alice receives her pro-rata half"
        );
        assertEq(
            revenue.balanceOf(bob),
            REVENUE / 2,
            "bob receives his pro-rata half"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "the normal epoch pays out all custody"
        );
    }
}