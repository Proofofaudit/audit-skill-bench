// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1TrustL01Test is Test {
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal operator = makeAddr("operator");
    address internal receiver = makeAddr("receiver");

    uint256 internal constant AMOUNT = 1_000_000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("althea1testaccount");
        require(revenue.transfer(address(nft), AMOUNT), "fund NFT");
    }

    function _tokens() internal view returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = address(revenue);
    }

    function _thresholds() internal view returns (uint256[] memory amounts) {
        amounts = new uint256[](1);
        amounts[0] = 123;
    }

    function test_H1TrustL01_Disproof_UnapprovedCallerCannotDrain() public {
        vm.prank(operator);
        vm.expectRevert(
            bytes(
                "caller is not the owner of the Account token and is not approved either"
            )
        );
        nft.withdrawBalancesTo(_tokens(), operator);

        assertEq(revenue.balanceOf(address(nft)), AMOUNT);
        assertEq(revenue.balanceOf(operator), 0);
    }

    function test_H1TrustL01_Disproof_ExplicitApprovalDelegatesTreasuryPowers()
        public
    {
        // The owner deliberately delegates authority over AccountId. This is
        // the same approval sequence the repository's liquidNFT.ts test uses
        // before calling every restricted function as the approved account.
        nft.approve(operator, nft.AccountId());
        assertEq(nft.getApproved(nft.AccountId()), operator);
        assertEq(nft.ownerOf(nft.AccountId()), address(this));

        address[] memory thresholdTokens = _tokens();
        uint256[] memory thresholdAmounts = _thresholds();
        vm.prank(operator);
        nft.setThresholds(thresholdTokens, thresholdAmounts);

        (address[] memory actualTokens, uint256[] memory actualAmounts) =
            nft.getThresholds();
        assertEq(actualTokens.length, 1);
        assertEq(actualTokens[0], address(revenue));
        assertEq(actualAmounts[0], 123);

        // The approved account may choose any recipient, exactly as the
        // function's authorization rule and the repository test specify.
        vm.prank(operator);
        nft.withdrawBalancesTo(_tokens(), receiver);

        assertEq(revenue.balanceOf(receiver), AMOUNT);
        assertEq(revenue.balanceOf(address(nft)), 0);
        assertEq(nft.ownerOf(nft.AccountId()), address(this));
    }
}
