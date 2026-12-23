// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1AsymmetryL05Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // equal honest holder
    address internal bob = makeAddr("bob"); // equal honest holder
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

    function _addDuplicateAndRelease() internal {
        // addManagedNFT accepts a second entry for an NFT already managed.
        erc.addManagedNFT(address(nft));
        assertEq(erc.ManagedNFTs(0), address(nft));
        assertEq(erc.ManagedNFTs(1), address(nft));

        // Releasing removes one copy and transfers AccountId away.
        erc.releaseManagedNFT(address(nft), manager);
        assertEq(nft.ownerOf(nft.AccountId()), manager);
        assertEq(erc.ManagedNFTs(0), address(nft), "stale duplicate remains");
    }

    function test_H1AsymmetryL05_DuplicateManagedNFTStrandsRevenueAfterRelease()
        public
    {
        _addDuplicateAndRelease();

        // The remaining entry points at an NFT the ERC20 no longer owns.
        // The keeper's collection call reverts on the NFT authorization check.
        vm.prank(keeper);
        vm.expectRevert(
            bytes("caller is not the owner of the Account token and is not approved either")
        );
        erc.withdrawFromAllManagedNFTs();

        // There is no second removal path: releaseManagedNFT transfers
        // AccountId out of the ERC20 first, and it no longer owns the token.
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), otherManager);
        assertEq(erc.ManagedNFTs(0), address(nft), "stale entry is unremovable");

        // The revenue the NFT holds can no longer reach the ERC20 or its
        // holders, so an otherwise payable epoch pays the honest holders 0.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(
            revenue.balanceOf(address(nft)),
            REVENUE,
            "revenue stays locked in the released NFT"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "nothing is collected for holders"
        );
        assertEq(revenue.balanceOf(alice), 0, "alice loses her epoch share");
        assertEq(revenue.balanceOf(bob), 0, "bob loses his epoch share");
    }

    function test_H1AsymmetryL05_Control_SingleManagedNFTCollectsAndDistributes()
        public
    {
        // Exactly one entry: no duplicate was added.
        assertEq(erc.ManagedNFTs(0), address(nft));

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "managed revenue reaches the ERC20"
        );
        assertEq(revenue.balanceOf(address(nft)), 0);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 500, "alice is paid her share");
        assertEq(revenue.balanceOf(bob), 500, "bob is paid his share");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}
