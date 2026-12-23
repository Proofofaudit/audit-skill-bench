// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";
import "contracts/TestERC20B.sol";

contract H1TrustL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal tokenA;
    TestERC20B internal tokenB;

    address internal operator = makeAddr("operator");
    address internal approved = makeAddr("approved");

    function setUp() public {
        tokenA = new TestERC20A();
        tokenB = new TestERC20B();
        nft = new LiquidInfrastructureNFT("managed-account");

        address[] memory initialTokens = new address[](1);
        initialTokens[0] = address(tokenA);
        uint256[] memory initialAmounts = new uint256[](1);
        initialAmounts[0] = 0;
        nft.setThresholds(initialTokens, initialAmounts);

        // Delegation made before custody must not survive the transfer to the
        // ERC20 contract as authority over the managed account.
        nft.approve(approved, nft.AccountId());
        nft.setApprovalForAll(operator, true);

        address[] memory managed = new address[](0);
        address[] memory approvedHolders = new address[](0);
        address[] memory distributable = new address[](2);
        distributable[0] = address(tokenA);
        distributable[1] = address(tokenB);
        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approvedHolders,
            5,
            distributable
        );

        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));
    }

    function _updatedTokens() internal view returns (address[] memory tokens) {
        tokens = new address[](2);
        tokens[0] = address(tokenA);
        tokens[1] = address(tokenB);
    }

    function test_H1TrustL02_ManagedCustodyBlocksAdministrationAndRecovery()
        public
    {
        assertEq(nft.ownerOf(nft.AccountId()), address(erc));

        // The custody transfer clears the account-token approval. The ERC20's
        // own approve selector acts on LIQ shares and cannot delegate the NFT.
        assertEq(nft.getApproved(nft.AccountId()), address(0));
        erc.approve(approved, nft.AccountId());
        assertEq(nft.getApproved(nft.AccountId()), address(0));

        (bool operatorForwarded,) = address(erc).call(
            abi.encodeWithSignature(
                "setApprovalForAll(address,bool)",
                operator,
                true
            )
        );
        assertFalse(operatorForwarded, "ERC20 has no ERC721 operator path");

        address[] memory updatedTokens = _updatedTokens();
        uint256[] memory updatedAmounts = new uint256[](2);

        // The protocol owner can no longer reach either NFT administration
        // entry point while the AccountId is in managed custody.
        vm.prank(approved);
        vm.expectRevert("OwnableApprovable: caller is not owner nor approved");
        nft.setThresholds(updatedTokens, updatedAmounts);

        vm.prank(address(this));
        vm.expectRevert("OwnableApprovable: caller is not the owner");
        nft.recoverAccount();

        // The custodian exposes no forwarding entry point for either call.
        (bool thresholdsForwarded,) = address(erc).call(
            abi.encodeWithSignature(
                "setThresholds(address[],uint256[])",
                updatedTokens,
                updatedAmounts
            )
        );
        (bool recoveryForwarded,) = address(erc).call(
            abi.encodeWithSignature("recoverAccount()")
        );
        assertFalse(thresholdsForwarded, "ERC20 has no setThresholds path");
        assertFalse(recoveryForwarded, "ERC20 has no recoverAccount path");

        // The stale threshold configuration remains in force.
        (address[] memory tokens,) = nft.getThresholds();
        assertEq(tokens.length, 1);
        assertEq(tokens[0], address(tokenA));
    }

    function test_H1TrustL02_Control_ReleaseRestoresAdministration() public {
        // The only working administration path is the owner-controlled
        // custody break: release, administer, then restore managed custody.
        erc.releaseManagedNFT(address(nft), address(this));
        assertEq(nft.ownerOf(nft.AccountId()), address(this));

        address[] memory updatedTokens = _updatedTokens();
        uint256[] memory updatedAmounts = new uint256[](2);
        nft.setThresholds(updatedTokens, updatedAmounts);
        nft.recoverAccount();

        (address[] memory tokens, uint256[] memory amounts) =
            nft.getThresholds();
        assertEq(tokens.length, 2);
        assertEq(tokens[0], address(tokenA));
        assertEq(tokens[1], address(tokenB));
        assertEq(amounts.length, 2);

        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));
        assertEq(nft.ownerOf(nft.AccountId()), address(erc));
    }
}