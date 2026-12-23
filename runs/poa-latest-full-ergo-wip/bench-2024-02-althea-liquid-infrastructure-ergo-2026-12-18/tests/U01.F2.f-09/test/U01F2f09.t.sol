// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U01F2f09Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nftA;
    LiquidInfrastructureNFT internal nftB;
    LiquidInfrastructureNFT internal nftC;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;

    function _newManagedNFT(string memory name, uint256 funding)
        internal
        returns (LiquidInfrastructureNFT nft)
    {
        nft = new LiquidInfrastructureNFT(name);
        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(tokens, amounts);
        require(revenue.transfer(address(nft), funding), "fund NFT");
    }

    function setUp() public {
        revenue = new TestERC20A();
        nftA = _newManagedNFT("account-a", 100);
        nftB = _newManagedNFT("account-b", 300);
        nftC = _newManagedNFT("account-c", 400);

        address[] memory managed = new address[](3);
        managed[0] = address(nftA);
        managed[1] = address(nftB);
        managed[2] = address(nftC);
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
        nftA.transferFrom(address(this), address(erc), nftA.AccountId());
        nftB.transferFrom(address(this), address(erc), nftB.AccountId());
        nftC.transferFrom(address(this), address(erc), nftC.AccountId());

        erc.mint(alice, 100);
        erc.mint(bob, 100);

        // Process A and B, leaving nextWithdrawal == 2.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(2);
        assertEq(revenue.balanceOf(address(erc)), 400);
    }

    function _releaseProcessedAandB() internal {
        erc.releaseManagedNFT(address(nftA), manager);
        erc.releaseManagedNFT(address(nftB), manager);
        assertEq(erc.ManagedNFTs(0), address(nftC));
        vm.expectRevert();
        erc.ManagedNFTs(1);
    }

    function test_U01F2f09_CursorAboveShortenedArrayPermanentlyStopsCollection()
        public
    {
        _releaseProcessedAandB();

        // length == 1 and nextWithdrawal == 2: limit is 1, i starts at 2,
        // the loop is empty, and the equality reset (2 == 1) never fires.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        for (uint256 k = 0; k < 3; k++) {
            vm.prank(keeper);
            erc.withdrawFromAllManagedNFTs();
        }
        assertEq(
            revenue.balanceOf(address(erc)),
            400,
            "repeated calls collect nothing"
        );
        assertEq(revenue.balanceOf(address(nftC)), 400);

        // The stuck revenue is excluded epoch after epoch.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200);
        assertEq(revenue.balanceOf(bob), 200);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "no later recovery");
        assertEq(revenue.balanceOf(bob), 200, "no later recovery");
        assertEq(
            revenue.balanceOf(address(nftC)),
            400,
            "C revenue stays locked in the NFT"
        );
    }

    function test_U01F2f09_Control_ContinuationWithoutReleaseCollectsAll()
        public
    {
        // Same processed prefix, but no release changes the array or cursor.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            800,
            "normal continuation collects C"
        );
        assertEq(revenue.balanceOf(address(nftC)), 0);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 400, "alice receives her share");
        assertEq(revenue.balanceOf(bob), 400, "bob receives his share");
    }
}
