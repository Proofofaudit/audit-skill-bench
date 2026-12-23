// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U01F1f05Test is Test {
    event ReleaseManagedNFT(address nft, address to);

    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal managedNft;
    LiquidInfrastructureNFT internal unmanagedNft;

    address internal recipient = makeAddr("recipient");

    function setUp() public {
        managedNft = new LiquidInfrastructureNFT("managed-account");
        unmanagedNft = new LiquidInfrastructureNFT("unmanaged-account");

        address[] memory managed = new address[](1);
        managed[0] = address(managedNft);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](0);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            5,
            distributable
        );

        managedNft.transferFrom(
            address(this),
            address(erc),
            managedNft.AccountId()
        );
        unmanagedNft.transferFrom(
            address(this),
            address(erc),
            unmanagedNft.AccountId()
        );
    }

    function test_U01F1f05_UnmanagedReleaseEmitsSuccessWithoutRemovingAnEntry()
        public
    {
        assertEq(erc.ManagedNFTs(0), address(managedNft));
        vm.expectRevert();
        erc.ManagedNFTs(1);

        // The ERC20 owns this NFT, so its transfer succeeds even though the
        // address is absent from ManagedNFTs. require(true) then lets the
        // release event report success without any collection update.
        vm.expectEmit(true, true, true, true);
        emit ReleaseManagedNFT(address(unmanagedNft), recipient);
        erc.releaseManagedNFT(address(unmanagedNft), recipient);

        assertEq(
            unmanagedNft.ownerOf(unmanagedNft.AccountId()),
            recipient,
            "the unmanaged NFT leaves the ERC20"
        );
        assertEq(
            erc.ManagedNFTs(0),
            address(managedNft),
            "the managed collection is unchanged"
        );
        vm.expectRevert();
        erc.ManagedNFTs(1);
    }

    function test_U01F1f05_Control_ManagedReleaseRemovesTheMatchingEntry()
        public
    {
        vm.expectEmit(true, true, true, true);
        emit ReleaseManagedNFT(address(managedNft), recipient);
        erc.releaseManagedNFT(address(managedNft), recipient);

        assertEq(
            managedNft.ownerOf(managedNft.AccountId()),
            recipient,
            "the managed NFT leaves the ERC20"
        );
        vm.expectRevert();
        erc.ManagedNFTs(0);
    }
}
