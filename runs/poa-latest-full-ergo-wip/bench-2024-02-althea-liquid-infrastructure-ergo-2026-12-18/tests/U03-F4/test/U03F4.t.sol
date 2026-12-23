// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U03F4Token {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U03F4Test is Test {
    address internal attacker = makeAddr("attacker");
    address internal operator = makeAddr("operator");
    address internal helper = makeAddr("helper");

    function _nft() internal returns (LiquidInfrastructureNFT) {
        return new LiquidInfrastructureNFT("althea1testaccount");
    }

    function test_TransferPathsShareAuthorizationGuard() public {
        LiquidInfrastructureNFT plain = _nft();
        LiquidInfrastructureNFT safe = _nft();

        vm.prank(attacker);
        vm.expectRevert(bytes("ERC721: transfer caller is not owner nor approved"));
        plain.transferFrom(address(this), attacker, 1);

        vm.prank(attacker);
        vm.expectRevert(bytes("ERC721: transfer caller is not owner nor approved"));
        safe.safeTransferFrom(address(this), attacker, 1);

        plain.transferFrom(address(this), attacker, 1);
        assertEq(plain.ownerOf(1), attacker);

        safe.safeTransferFrom(address(this), attacker, 1);
        assertEq(safe.ownerOf(1), attacker);
    }

    function test_OperatorCreatedTokenApprovalSurvivesRevocation() public {
        LiquidInfrastructureNFT nft = _nft();
        U03F4Token token = new U03F4Token();
        token.mint(address(nft), 1_000e18);

        nft.setApprovalForAll(operator, true);

        // An operator-for-all can create a token-specific approval for a helper.
        vm.prank(operator);
        nft.approve(helper, 1);
        assertEq(nft.getApproved(1), helper);

        // The owner's ordinary revocation clears only the operator-for-all bit.
        nft.setApprovalForAll(operator, false);
        assertFalse(nft.isApprovedForAll(address(this), operator));
        assertEq(nft.getApproved(1), helper);

        address[] memory tokens = new address[](1);
        tokens[0] = address(token);

        vm.prank(helper);
        nft.withdrawBalancesTo(tokens, helper);

        assertEq(token.balanceOf(helper), 1_000e18);
        assertEq(token.balanceOf(address(nft)), 0);
    }
}
