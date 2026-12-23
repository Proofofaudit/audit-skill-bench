// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

/// @notice A non-empty contract with no function or fallback that can move an ERC721.
contract InertRecipient {}

contract U01F3f06Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;
    InertRecipient internal inert;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant ACCRUED = 1000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("account-a");
        inert = new InertRecipient();

        address[] memory thresholds = new address[](1);
        thresholds[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(thresholds, amounts);
        require(revenue.transfer(address(nft), ACCRUED), "fund NFT revenue");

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

    function test_U01F3f06_UnsafeRecipientPermanentlyLocksAccountAndRevenue() public {
        assertTrue(address(inert).code.length > 0, "recipient is a contract");
        assertEq(revenue.balanceOf(address(nft)), ACCRUED, "account holds revenue");

        // releaseManagedNFT uses transferFrom, which does not check the recipient.
        erc.releaseManagedNFT(address(nft), address(inert));

        assertEq(nft.ownerOf(nft.AccountId()), address(inert), "inert recipient owns AccountId");
        vm.expectRevert();
        erc.ManagedNFTs(0);
        assertEq(revenue.balanceOf(address(nft)), ACCRUED, "revenue remains trapped in the NFT");
        assertEq(revenue.balanceOf(address(erc)), 0, "holders cannot receive the trapped revenue");

        // The recipient has no callable path to transfer the NFT or withdraw its balances.
        (bool moved, ) = address(inert).call(
            abi.encodeWithSelector(
                IERC721.transferFrom.selector,
                address(inert),
                manager,
                nft.AccountId()
            )
        );
        assertFalse(moved, "recipient cannot move AccountId");
        assertEq(nft.ownerOf(nft.AccountId()), address(inert), "AccountId remains locked");

        // The ERC20 exposes no rescue path: its managed-collection call no longer knows the NFT.
        vm.prank(manager);
        erc.withdrawFromAllManagedNFTs();
        assertEq(revenue.balanceOf(address(erc)), 0, "no managed withdrawal can collect the revenue");
        assertEq(revenue.balanceOf(address(nft)), ACCRUED, "all 1000 revenue units stay locked");
    }

    function test_U01F3f06_Control_ReleaseToEOAOwnerCanUseAccount() public {
        // Ordinary release to an owner-controlled recipient retains full NFT utility.
        erc.releaseManagedNFT(address(nft), manager);
        assertEq(nft.ownerOf(nft.AccountId()), manager, "manager owns AccountId");
        vm.expectRevert();
        erc.ManagedNFTs(0);

        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        vm.prank(manager);
        nft.withdrawBalances(tokens);

        assertEq(revenue.balanceOf(manager), ACCRUED, "manager can withdraw account revenue");
        assertEq(revenue.balanceOf(address(nft)), 0, "NFT was settled");
    }

    function test_U01F3f06_SafeTransferWouldRejectInertRecipient() public {
        // Isolate the receiver check that the release path omits.
        uint256 accountId = nft.AccountId();
        vm.prank(address(erc));
        vm.expectRevert();
        nft.safeTransferFrom(address(erc), address(inert), accountId);
        assertEq(nft.ownerOf(accountId), address(erc), "custody remains with the ERC20");
        assertEq(erc.ManagedNFTs(0), address(nft), "managed entry remains configured");
    }
}