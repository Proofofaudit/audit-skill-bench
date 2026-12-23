// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1AsymmetryL07Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal unownedNft;
    LiquidInfrastructureNFT internal validNft;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");
    address internal outsideNftOwner = makeAddr("outsideNftOwner");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant VALID_REVENUE = 1_000;

    function _newNFT(
        string memory name,
        address initialOwner,
        uint256 funding
    ) internal returns (LiquidInfrastructureNFT nft) {
        if (initialOwner != address(this)) vm.prank(initialOwner);
        nft = new LiquidInfrastructureNFT(name);

        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;

        if (initialOwner != address(this)) vm.prank(initialOwner);
        nft.setThresholds(tokens, amounts);

        if (funding > 0) {
            require(revenue.transfer(address(nft), funding), "fund NFT revenue");
        }
    }

    function _deploy(
        address[] memory managed,
        address[] memory approved
    ) internal returns (LiquidInfrastructureERC20) {
        address[] memory distributable = new address[](1);
        distributable[0] = address(revenue);
        return
            new LiquidInfrastructureERC20(
                "Liquid Infrastructure",
                "LIQ",
                managed,
                approved,
                PERIOD,
                distributable
            );
    }

    function setUp() public {
        revenue = new TestERC20A();
        unownedNft = _newNFT("unowned-account", outsideNftOwner, 0);
        validNft = _newNFT("valid-account", address(this), VALID_REVENUE);

        address[] memory managed = new address[](2);
        managed[0] = address(unownedNft);
        managed[1] = address(validNft);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;

        erc = _deploy(managed, approved);
        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function test_H1AsymmetryL07_UnownedConstructorEntryBlocksValidNFTAndRelease()
        public
    {
        // Complete the ordinary custody handoff for the legitimate second NFT.
        validNft.transferFrom(address(this), address(erc), validNft.AccountId());
        assertEq(validNft.ownerOf(validNft.AccountId()), address(erc));
        assertEq(unownedNft.ownerOf(unownedNft.AccountId()), outsideNftOwner);

        // The constructor accepted the outside-owned NFT at index 0. The
        // keeper cannot reach the valid ERC20-owned NFT at index 1.
        vm.prank(keeper);
        vm.expectRevert(
            bytes("caller is not the owner of the Account token and is not approved either")
        );
        erc.withdrawFromManagedNFTs(1);

        vm.prank(keeper);
        vm.expectRevert(
            bytes("caller is not the owner of the Account token and is not approved either")
        );
        erc.withdrawFromAllManagedNFTs();

        // releaseManagedNFT transfers AccountId from the ERC20 before its
        // removal loop, so it cannot remove the unowned constructor entry.
        vm.expectRevert();
        erc.releaseManagedNFT(address(unownedNft), manager);
        assertEq(erc.ManagedNFTs(0), address(unownedNft), "bad entry remains");
        assertEq(erc.ManagedNFTs(1), address(validNft), "valid entry is blocked");

        // The epoch completes from the zero collected balance. The valid
        // managed NFT still holds the 1,000 units owed to this epoch.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);

        assertEq(
            revenue.balanceOf(address(validNft)),
            VALID_REVENUE,
            "valid NFT revenue remains uncollected"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "nothing reaches the ERC20 for distribution"
        );
        assertEq(revenue.balanceOf(alice), 0, "alice receives no epoch revenue");
        assertEq(revenue.balanceOf(bob), 0, "bob receives no epoch revenue");
    }

    function test_H1AsymmetryL07_Control_OwnedConstructorEntryCollectsAndReleases()
        public
    {
        // The same constructor path works once the legitimate NFT is in the
        // ERC20's custody: collection, distribution and release all complete.
        address[] memory managed = new address[](1);
        managed[0] = address(validNft);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        LiquidInfrastructureERC20 clean = _deploy(managed, approved);

        validNft.transferFrom(address(this), address(clean), validNft.AccountId());
        clean.mint(alice, 100);
        clean.mint(bob, 100);

        vm.prank(keeper);
        clean.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(clean)),
            VALID_REVENUE,
            "owned NFT revenue is collected"
        );
        assertEq(revenue.balanceOf(address(validNft)), 0);

        vm.roll(clean.LastDistribution() + PERIOD);
        vm.prank(keeper);
        clean.distribute(2);
        assertEq(revenue.balanceOf(alice), 500, "alice is paid her share");
        assertEq(revenue.balanceOf(bob), 500, "bob is paid his share");

        clean.releaseManagedNFT(address(validNft), manager);
        assertEq(validNft.ownerOf(validNft.AccountId()), manager);
    }
}