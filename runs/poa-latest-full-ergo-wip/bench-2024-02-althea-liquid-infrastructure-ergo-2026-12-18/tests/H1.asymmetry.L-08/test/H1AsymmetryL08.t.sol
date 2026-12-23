// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";
import "contracts/TestERC20B.sol";

contract H1AsymmetryL08Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;
    TestERC20B internal newRevenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant REVENUE = 400;
    uint256 internal constant NEW_REVENUE = 200;

    function setUp() public {
        revenue = new TestERC20A();
        newRevenue = new TestERC20B();
        nft = new LiquidInfrastructureNFT("managed-account");

        // Initial operating configuration only covers the original token.
        address[] memory initialTokens = new address[](1);
        initialTokens[0] = address(revenue);
        uint256[] memory initialAmounts = new uint256[](1);
        initialAmounts[0] = 0;
        nft.setThresholds(initialTokens, initialAmounts);

        require(revenue.transfer(address(nft), REVENUE), "fund revenue");
        require(
            newRevenue.transfer(address(nft), NEW_REVENUE),
            "fund new revenue"
        );

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](2);
        distributable[0] = address(revenue);
        distributable[1] = address(newRevenue);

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
    }

    function _updatedTokens() internal view returns (address[] memory tokens) {
        tokens = new address[](2);
        tokens[0] = address(revenue);
        tokens[1] = address(newRevenue);
    }

    function test_H1AsymmetryL08_ManagedCustodyBlocksAdministrationAndNewRevenue()
        public
    {
        address[] memory updatedTokens = _updatedTokens();
        uint256[] memory updatedAmounts = new uint256[](2);

        // The protocol owner is no longer the NFT owner, so the NFT's own
        // owner-only administration entry points reject every direct call.
        vm.prank(address(this));
        vm.expectRevert("OwnableApprovable: caller is not owner nor approved");
        nft.setThresholds(updatedTokens, updatedAmounts);

        vm.prank(address(this));
        vm.expectRevert("OwnableApprovable: caller is not the owner");
        nft.recoverAccount();

        // The ERC20 custodian exposes neither forwarding entry point.
        (bool setForwarded,) = address(erc).call(
            abi.encodeWithSignature(
                "setThresholds(address[],uint256[])",
                updatedTokens,
                updatedAmounts
            )
        );
        (bool recoverForwarded,) = address(erc).call(
            abi.encodeWithSignature("recoverAccount()")
        );
        assertFalse(setForwarded, "ERC20 has no setThresholds forwarding");
        assertFalse(recoverForwarded, "ERC20 has no recoverAccount forwarding");

        // Collection reads the stale threshold token list. The newly arrived
        // revenue token is therefore left behind in the managed NFT.
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "the original threshold token is collected"
        );
        assertEq(
            newRevenue.balanceOf(address(erc)),
            0,
            "the unlisted token is not collected"
        );
        assertEq(
            newRevenue.balanceOf(address(nft)),
            NEW_REVENUE,
            "new revenue remains in the managed NFT"
        );

        // A completed epoch omits that NFT-held value from holder payouts.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "alice receives old token share");
        assertEq(revenue.balanceOf(bob), 200, "bob receives old token share");
        assertEq(
            newRevenue.balanceOf(alice),
            0,
            "alice receives none of the omitted token"
        );
        assertEq(
            newRevenue.balanceOf(bob),
            0,
            "bob receives none of the omitted token"
        );
        assertEq(
            newRevenue.balanceOf(address(nft)),
            NEW_REVENUE,
            "new revenue remains stranded after distribution"
        );
    }

    function test_H1AsymmetryL08_Control_ReleasedNFTRestoresAdministration()
        public
    {
        // The recovery path exists only after breaking managed custody.
        erc.releaseManagedNFT(address(nft), address(this));
        assertEq(nft.ownerOf(nft.AccountId()), address(this));

        address[] memory updatedTokens = _updatedTokens();
        uint256[] memory updatedAmounts = new uint256[](2);
        nft.setThresholds(updatedTokens, updatedAmounts);
        nft.recoverAccount();

        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(revenue.balanceOf(address(erc)), REVENUE);
        assertEq(newRevenue.balanceOf(address(erc)), NEW_REVENUE);
        assertEq(newRevenue.balanceOf(address(nft)), 0);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200);
        assertEq(revenue.balanceOf(bob), 200);
        assertEq(newRevenue.balanceOf(alice), 100);
        assertEq(newRevenue.balanceOf(bob), 100);
    }
}