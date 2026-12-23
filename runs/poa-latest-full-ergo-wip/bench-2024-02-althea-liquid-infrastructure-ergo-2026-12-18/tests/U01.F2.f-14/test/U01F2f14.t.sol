// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

/// @notice U01.F2.f-14: an outside-owned NFT accepted by the constructor has
///         no withdrawal or release path, and blocks the valid later NFT.
contract U01F2f14Test is Test {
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

    function test_U01F2f14_ConstructorEntryBlocksValidNFTAndHasNoRelease()
        public
    {
        validNft.transferFrom(address(this), address(erc), validNft.AccountId());
        assertEq(validNft.ownerOf(validNft.AccountId()), address(erc));
        assertEq(unownedNft.ownerOf(unownedNft.AccountId()), outsideNftOwner);

        // The direct constructor assignment accepts the outside-owned entry.
        assertEq(erc.ManagedNFTs(0), address(unownedNft));
        assertEq(erc.ManagedNFTs(1), address(validNft));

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

        // releaseManagedNFT transfers custody before its removal loop.
        vm.expectRevert();
        erc.releaseManagedNFT(address(unownedNft), manager);
        assertEq(erc.ManagedNFTs(0), address(unownedNft), "bad entry remains");
        assertEq(erc.ManagedNFTs(1), address(validNft), "valid entry is blocked");

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);

        assertEq(
            revenue.balanceOf(address(validNft)),
            VALID_REVENUE,
            "valid NFT revenue remains uncollected"
        );
        assertEq(revenue.balanceOf(address(erc)), 0, "nothing is collected");
        assertEq(revenue.balanceOf(alice), 0, "alice loses her epoch revenue");
        assertEq(revenue.balanceOf(bob), 0, "bob loses his epoch revenue");
    }

    function test_U01F2f14_Control_OwnedConstructorEntryCollectsAndReleases()
        public
    {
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