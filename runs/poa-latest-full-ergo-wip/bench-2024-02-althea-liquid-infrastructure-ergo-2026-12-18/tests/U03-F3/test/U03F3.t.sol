// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract SelfDestinationToken {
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

contract U03F3Test is Test {
    event SuccessfulWithdrawal(address to, address[] erc20s, uint256[] amounts);

    address internal attacker = makeAddr("attacker");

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

    function test_SelfDestinationEmitsSuccessWithoutMovingBalance() public {
        LiquidInfrastructureNFT nft = _nft();
        SelfDestinationToken token = new SelfDestinationToken();
        token.mint(address(nft), 1000);

        address[] memory tokens = new address[](1);
        tokens[0] = address(token);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 1000;

        vm.expectEmit(true, true, true, true);
        emit SuccessfulWithdrawal(address(nft), tokens, amounts);
        nft.withdrawBalancesTo(tokens, address(nft));

        assertEq(token.balanceOf(address(nft)), 1000);
    }
}