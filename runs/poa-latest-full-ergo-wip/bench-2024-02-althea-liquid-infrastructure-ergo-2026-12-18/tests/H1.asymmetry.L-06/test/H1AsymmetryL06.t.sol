// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1AsymmetryL06Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nftA;
    LiquidInfrastructureNFT internal nftB;
    LiquidInfrastructureNFT internal nftC;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // equal honest holder
    address internal bob = makeAddr("bob"); // equal honest holder
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant A_REVENUE = 100;
    uint256 internal constant B_REVENUE = 300;
    uint256 internal constant C_REVENUE = 400;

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
        require(revenue.transfer(address(nft), funding), "fund NFT revenue");
    }

    function setUp() public {
        revenue = new TestERC20A();
        nftA = _newManagedNFT("account-a", A_REVENUE);
        nftB = _newManagedNFT("account-b", B_REVENUE);
        nftC = _newManagedNFT("account-c", C_REVENUE);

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
    }

    function _collectPrefixThenReleaseA() internal {
        // Keeper processes A and B, leaving C as the only unprocessed NFT.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(2);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "only A and B were collected"
        );

        // Routine owner release: swap-and-pop puts unprocessed C at index 0.
        erc.releaseManagedNFT(address(nftA), manager);
        assertEq(nftA.ownerOf(nftA.AccountId()), manager);
        assertEq(erc.ManagedNFTs(0), address(nftC), "C moved into index 0");
        assertEq(erc.ManagedNFTs(1), address(nftB));
    }

    function test_H1AsymmetryL06_ReleaseSkipsUnprocessedNFTForEpoch() public {
        _collectPrefixThenReleaseA();

        // The permissionless continuation starts at the stale cursor. The
        // shortened length makes the loop empty, then the equality reset
        // clears the cursor without ever visiting C at index 0.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "the empty continuation leaves C's revenue uncollected"
        );
        assertEq(
            revenue.balanceOf(address(nftC)),
            C_REVENUE,
            "C still holds its revenue"
        );

        // The epoch uses the under-collected balance, so both honest holders
        // are paid only from A and B while C's 400 sits out this epoch.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "alice misses C's share");
        assertEq(revenue.balanceOf(bob), 200, "bob misses C's share");
        assertEq(
            revenue.balanceOf(address(nftC)),
            C_REVENUE,
            "C's 400 is excluded from the completed epoch"
        );
    }

    function test_H1AsymmetryL06_Control_ContinuationWithoutReleaseCollectsAll()
        public
    {
        // Same partial collection, but no release changes indices or length.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(2);
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE,
            "all three NFTs are collected"
        );
        assertEq(revenue.balanceOf(address(nftC)), 0, "C was withdrawn");

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 400, "alice receives her full share");
        assertEq(revenue.balanceOf(bob), 400, "bob receives his full share");
    }
}