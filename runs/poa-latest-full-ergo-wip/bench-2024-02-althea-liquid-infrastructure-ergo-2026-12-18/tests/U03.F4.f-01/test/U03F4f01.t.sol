// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U03F4F01Test is Test {
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal operator = makeAddr("operator");
    address internal helper = makeAddr("helper");

    uint256 internal constant AMOUNT = 1_000_000;

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f4f01");
        revenue = new TestERC20A();
        revenue.mint(address(nft), AMOUNT);
    }

    function _tokens() internal view returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = address(revenue);
    }

    function test_U03F4f01_OperatorCreatedApprovalSurvivesRevocationAndDrainsTreasury()
        public
    {
        uint256 accountId = nft.AccountId();

        nft.setApprovalForAll(operator, true);
        vm.prank(operator);
        nft.approve(helper, accountId);
        assertEq(nft.getApproved(accountId), helper);

        nft.setApprovalForAll(operator, false);
        assertFalse(nft.isApprovedForAll(address(this), operator));
        assertEq(nft.getApproved(accountId), helper);

        vm.prank(helper);
        nft.withdrawBalancesTo(_tokens(), helper);

        assertEq(revenue.balanceOf(helper), AMOUNT);
        assertEq(revenue.balanceOf(address(nft)), 0);
    }

    function test_U03F4f01_Control_RevocationBlocksOperatorAndOwnerRetainsAccess()
        public
    {
        uint256 ownerBalanceBefore = revenue.balanceOf(address(this));

        nft.setApprovalForAll(operator, true);
        nft.setApprovalForAll(operator, false);

        vm.prank(operator);
        vm.expectRevert(
            bytes(
                "caller is not the owner of the Account token and is not approved either"
            )
        );
        nft.withdrawBalancesTo(_tokens(), operator);

        assertEq(revenue.balanceOf(address(nft)), AMOUNT);
        nft.withdrawBalances(_tokens());
        assertEq(revenue.balanceOf(address(this)), ownerBalanceBefore + AMOUNT);
        assertEq(revenue.balanceOf(address(nft)), 0);
    }
}
