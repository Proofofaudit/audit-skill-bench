// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";
import "contracts/AuditMocks.sol";

contract H1BoundaryL05Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal healthy;
    BlacklistERC20 internal blocked;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant HEALTHY_REVENUE = 1000;
    uint256 internal constant BLOCKED_REVENUE = 400;

    function setUp() public {
        healthy = new TestERC20A();
        blocked = new BlacklistERC20();
        nft = new LiquidInfrastructureNFT("managed-account");

        // The healthy token is deliberately first: its successful transfer
        // must be rolled back when the later threshold token reverts.
        address[] memory thresholds = new address[](2);
        thresholds[0] = address(healthy);
        thresholds[1] = address(blocked);
        uint256[] memory amounts = new uint256[](2);
        nft.setThresholds(thresholds, amounts);

        healthy.mint(address(nft), HEALTHY_REVENUE);
        require(blocked.transfer(address(nft), BLOCKED_REVENUE), "fund blocked");

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](2);
        distributable[0] = address(healthy);
        distributable[1] = address(blocked);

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

        erc.mint(alice, 100);
        erc.mint(bob, 100);

        // The threshold token now reverts every transfer from the NFT.
        blocked.setBlacklist(address(nft), true);
    }

    function test_H1BoundaryL05_BlockedThresholdRollsBackHealthyCollectionAndEpoch()
        public
    {
        // numWithdrawals selects managed NFTs, not a subset of their tokens.
        vm.prank(keeper);
        vm.expectRevert("blacklisted");
        erc.withdrawFromManagedNFTs(1);

        assertEq(
            healthy.balanceOf(address(nft)),
            HEALTHY_REVENUE,
            "healthy transfer rolled back with the failing token"
        );
        assertEq(
            healthy.balanceOf(address(erc)),
            0,
            "ERC20 receives none of the healthy revenue"
        );
        assertEq(
            blocked.balanceOf(address(nft)),
            BLOCKED_REVENUE,
            "blocked token remains in the NFT"
        );

        vm.prank(keeper);
        vm.expectRevert("blacklisted");
        erc.withdrawFromAllManagedNFTs();

        // The failed collection also excludes the healthy revenue from the
        // epoch's distribution snapshot.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(healthy.balanceOf(alice), 0, "alice receives no healthy revenue");
        assertEq(healthy.balanceOf(bob), 0, "bob receives no healthy revenue");
        assertEq(
            healthy.balanceOf(address(nft)),
            HEALTHY_REVENUE,
            "healthy revenue stays locked in the NFT"
        );
    }

    function test_H1BoundaryL05_Control_UnblockedThresholdCollectsAndDistributes()
        public
    {
        // The owner can recover by breaking managed custody and removing the
        // blocked token from the threshold list. Same balances, only the
        // threshold configuration differs from the harm test.
        erc.releaseManagedNFT(address(nft), address(this));
        address[] memory thresholds = new address[](1);
        thresholds[0] = address(healthy);
        uint256[] memory amounts = new uint256[](1);
        nft.setThresholds(thresholds, amounts);
        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);

        assertEq(
            healthy.balanceOf(address(erc)),
            HEALTHY_REVENUE,
            "healthy revenue reaches the ERC20"
        );
        assertEq(
            healthy.balanceOf(address(nft)),
            0,
            "healthy revenue leaves the NFT"
        );
        assertEq(
            blocked.balanceOf(address(nft)),
            BLOCKED_REVENUE,
            "unlisted blocked token does not prevent healthy collection"
        );

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(healthy.balanceOf(alice), 500, "alice receives her share");
        assertEq(healthy.balanceOf(bob), 500, "bob receives his share");
    }
}
