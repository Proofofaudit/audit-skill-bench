// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U01F1F06Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");
    address internal otherManager = makeAddr("otherManager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant REVENUE = 1_000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("account");

        address[] memory thresholds = new address[](1);
        thresholds[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(thresholds, amounts);
        require(revenue.transfer(address(nft), REVENUE), "fund NFT revenue");

        address[] memory managed = new address[](1);
        managed[0] = address(nft);
        address[] memory approved = new address[](1);
        approved[0] = alice;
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
    }

    function test_U01F1F06_DuplicateManagedNFTLeavesUnremovableStaleEntry()
        public
    {
        // addManagedNFT accepts the same NFT a second time.
        erc.addManagedNFT(address(nft));
        assertEq(erc.ManagedNFTs(0), address(nft));
        assertEq(erc.ManagedNFTs(1), address(nft));

        // One release transfers AccountId out and removes only one entry.
        erc.releaseManagedNFT(address(nft), manager);
        assertEq(nft.ownerOf(nft.AccountId()), manager);
        assertEq(erc.ManagedNFTs(0), address(nft), "stale duplicate remains");

        // The keeper now reverts on the released NFT's authorization check.
        vm.prank(keeper);
        vm.expectRevert(
            bytes("caller is not the owner of the Account token and is not approved either")
        );
        erc.withdrawFromAllManagedNFTs();

        // A second release also reverts because the ERC20 no longer owns it.
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), otherManager);
        assertEq(erc.ManagedNFTs(0), address(nft), "stale entry is unremovable");
    }

    function test_U01F1F06_Control_SingleEntryCollectsRevenue() public {
        assertEq(erc.ManagedNFTs(0), address(nft));

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();

        assertEq(revenue.balanceOf(address(erc)), REVENUE);
        assertEq(revenue.balanceOf(address(nft)), 0);
    }
}
