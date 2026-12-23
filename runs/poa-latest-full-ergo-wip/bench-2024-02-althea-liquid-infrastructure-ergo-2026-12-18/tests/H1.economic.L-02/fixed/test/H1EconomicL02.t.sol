// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1EconomicL02Test is Test {
    uint256 internal constant PERIOD = 5;
    uint256 internal constant SHARES = 500 ether;
    uint256 internal constant REVENUE = 1_000_000 ether;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");
    address internal spender = makeAddr("spender");

    TestERC20A internal revenue;
    LiquidInfrastructureNFT internal nft;
    LiquidInfrastructureERC20 internal erc;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("managed-account");

        // The managed NFT reports the revenue token and accumulates the
        // revenue before any holder exits.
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
            PERIOD,
            distributable
        );
        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));

        erc.mint(alice, SHARES);
        erc.mint(bob, SHARES);

        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_H1EconomicL02_BurnAndDistributeExitsBeforeAccruedRevenue() public {
        assertEq(revenue.balanceOf(address(erc)), 0, "revenue still in NFT custody");
        assertEq(revenue.balanceOf(address(nft)), REVENUE, "NFT holds accrued revenue");

        // Bob uses the advertised convenience exit. The wrapper only settles
        // the zero on-hand balance and then burns Bob's shares.
        vm.prank(bob);
        erc.burnAndDistribute(SHARES);

        assertEq(erc.balanceOf(bob), 0, "bob burned his shares");
        assertEq(erc.totalSupply(), SHARES, "alice is the only remaining supply");
        assertEq(revenue.balanceOf(bob), 0, "bob received none of the accrued revenue");

        // Alice collects the managed revenue after Bob is gone and, owning
        // 100% of supply, receives the whole amount.
        vm.prank(alice);
        erc.withdrawFromAllManagedNFTs();
        assertEq(revenue.balanceOf(address(erc)), REVENUE, "revenue collected");

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(alice);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(bob), 0, "bob is excluded from the later epoch");
        assertEq(
            revenue.balanceOf(alice),
            REVENUE,
            "alice captures bob's 500,000 ether share"
        );
    }

    function test_H1EconomicL02_BurnFromAndDistributeSameOrdering() public {
        vm.prank(bob);
        erc.approve(spender, SHARES);

        // The allowance-based convenience exit has the same ordering.
        vm.prank(spender);
        erc.burnFromAndDistribute(bob, SHARES);

        assertEq(erc.balanceOf(bob), 0, "bob's shares burned through allowance");
        assertEq(revenue.balanceOf(bob), 0, "bob received no accrued revenue");

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(alice);
        erc.distributeToAllHolders();

        assertEq(revenue.balanceOf(bob), 0, "bob receives nothing after exit");
        assertEq(
            revenue.balanceOf(alice),
            REVENUE,
            "alice captures the entire accrued revenue"
        );
    }

    function test_H1EconomicL02_Control_CollectBeforeExitPaysBobHalf() public {
        // Control: the same exit after managed revenue is collected first.
        // Bob is still a 50% holder when the epoch settles, so he keeps his share.
        vm.prank(bob);
        erc.withdrawFromAllManagedNFTs();

        vm.prank(bob);
        erc.burnAndDistribute(SHARES);

        assertEq(erc.balanceOf(bob), 0, "control bob burned his shares");
        assertEq(erc.totalSupply(), SHARES, "control alice remains");
        assertEq(
            revenue.balanceOf(bob),
            REVENUE / 2,
            "bob keeps his pro-rata half"
        );
        assertEq(
            revenue.balanceOf(alice),
            REVENUE / 2,
            "alice receives only her pro-rata half"
        );
    }
}