// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1EconomicL03Test is Test {
    uint256 internal constant PERIOD = 5;
    uint256 internal constant PRE_MINT_SHARES = 1_000_000 ether;
    uint256 internal constant NEW_SHARES = 500_000 ether;
    uint256 internal constant REVENUE = 3_000_000 ether;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    TestERC20A internal revenue;
    LiquidInfrastructureNFT internal nft;
    LiquidInfrastructureERC20 internal erc;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("managed-account");

        // Revenue has already accrued in managed-NFT custody before the mint.
        address[] memory thresholds = new address[](1);
        thresholds[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(thresholds, amounts);
        require(revenue.transfer(address(nft), REVENUE), "fund managed NFT");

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

        erc.mint(alice, PRE_MINT_SHARES);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_H1EconomicL03_MintAndDistributeDilutesPreMintRevenue() public {
        assertEq(
            revenue.balanceOf(address(nft)),
            REVENUE,
            "managed NFT holds the pre-mint revenue"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "wrapper has no on-hand revenue to distribute"
        );

        // The owner uses the convenience mint. It settles only the zero
        // on-hand balance, then admits the new supply to the next epoch.
        erc.mintAndDistribute(bob, NEW_SHARES);
        assertEq(erc.balanceOf(bob), NEW_SHARES, "new investor received shares");
        assertEq(
            erc.totalSupply(),
            PRE_MINT_SHARES + NEW_SHARES,
            "new supply is one third of the total"
        );

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distributeToAllHolders();

        // The 3,000,000-token pre-mint revenue is split 2:1 after the mint.
        // Alice should have received all 3,000,000 before any new supply existed.
        assertEq(
            revenue.balanceOf(bob),
            1_000_000 ether,
            "new supply captures one third of pre-mint revenue"
        );
        assertEq(
            revenue.balanceOf(alice),
            2_000_000 ether,
            "old holder receives only two thirds"
        );
        assertEq(
            REVENUE - revenue.balanceOf(alice),
            1_000_000 ether,
            "old holder permanently loses one third"
        );
    }

    function test_H1EconomicL03_Control_CollectBeforeMintProtectsAccruedRevenue() public {
        // Control: collect while Alice is still the only holder, then use the
        // same convenience mint. The accrued revenue is settled before Bob exists.
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();

        erc.mintAndDistribute(bob, NEW_SHARES);

        assertEq(
            revenue.balanceOf(alice),
            REVENUE,
            "old holder keeps the entire pre-mint revenue"
        );
        assertEq(
            revenue.balanceOf(bob),
            0,
            "new supply has no claim on revenue settled before its mint"
        );
        assertEq(
            erc.balanceOf(bob),
            NEW_SHARES,
            "control still mints the new position"
        );
    }
}
