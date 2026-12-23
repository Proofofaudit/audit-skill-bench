// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U03F3F01Test is Test {
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal operator = makeAddr("operator");
    address internal receiver = makeAddr("receiver");

    uint256 internal constant AMOUNT = 1_000_000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("althea1u03f3f01");
        require(revenue.transfer(address(nft), AMOUNT), "fund NFT");
    }

    function _tokens() internal view returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = address(revenue);
    }

    function _thresholds() internal pure returns (uint256[] memory amounts) {
        amounts = new uint256[](1);
        amounts[0] = 123;
    }

    function test_U03F3f01_Disproof_UnapprovedCallerCannotTouchTreasury()
        public
    {
        vm.prank(operator);
        vm.expectRevert(
            bytes(
                "caller is not the owner of the Account token and is not approved either"
            )
        );
        nft.withdrawBalancesTo(_tokens(), receiver);

        vm.prank(operator);
        vm.expectRevert("OwnableApprovable: caller is not owner nor approved");
        nft.setThresholds(_tokens(), _thresholds());

        assertEq(revenue.balanceOf(address(nft)), AMOUNT);
        assertEq(revenue.balanceOf(receiver), 0);
        assertEq(nft.ownerOf(nft.AccountId()), address(this));
    }

    function test_U03F3f01_Disproof_ExplicitApprovalDelegatesTreasuryPowers()
        public
    {
        // The owner deliberately delegates AccountId through the ERC721
        // approval surface; no ownership transfer occurs.
        nft.approve(operator, nft.AccountId());
        assertEq(nft.getApproved(nft.AccountId()), operator);
        assertEq(nft.ownerOf(nft.AccountId()), address(this));

        vm.prank(operator);
        nft.setThresholds(_tokens(), _thresholds());

        (address[] memory actualTokens, uint256[] memory actualAmounts) = nft
            .getThresholds();
        assertEq(actualTokens.length, 1);
        assertEq(actualTokens[0], address(revenue));
        assertEq(actualAmounts[0], 123);

        // The approved account may choose the recipient. This is the access
        // rule stated on withdrawBalancesTo and exercised by the repo tests.
        vm.prank(operator);
        nft.withdrawBalancesTo(_tokens(), receiver);

        assertEq(revenue.balanceOf(receiver), AMOUNT);
        assertEq(revenue.balanceOf(address(nft)), 0);
        assertEq(nft.ownerOf(nft.AccountId()), address(this));
    }

    function test_U03F3f01_Control_OwnerWithdrawsWithoutDelegation() public {
        uint256 ownerBalanceBefore = revenue.balanceOf(address(this));

        nft.withdrawBalances(_tokens());

        assertEq(revenue.balanceOf(address(this)), ownerBalanceBefore + AMOUNT);
        assertEq(revenue.balanceOf(address(nft)), 0);
    }
}
