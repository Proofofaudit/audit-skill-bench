// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

/// @dev A token that permits transfers to the zero address by burning them.
contract U03F2F07ZeroTransferToken {
    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        if (to == address(0)) {
            totalSupply -= amount;
        } else {
            balanceOf[to] += amount;
        }
        return true;
    }
}

contract U03F2F07Test is Test {
    LiquidInfrastructureNFT internal nft;
    U03F2F07ZeroTransferToken internal zeroTransferToken;
    TestERC20A internal standardToken;
    address internal accountOwner = makeAddr("accountOwner");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f2f07");
        zeroTransferToken = new U03F2F07ZeroTransferToken();
        standardToken = new TestERC20A();
        zeroTransferToken.mint(address(nft), 1_000);
        standardToken.mint(address(nft), 1_000);
        nft.transferFrom(address(this), accountOwner, nft.AccountId());
    }

    function test_U03F2f07_ZeroDestinationBurnsZeroTransferTokenBalance()
        public
    {
        address[] memory tokens = new address[](1);
        tokens[0] = address(zeroTransferToken);

        vm.prank(accountOwner);
        nft.withdrawBalancesTo(tokens, address(0));

        assertEq(
            zeroTransferToken.balanceOf(address(nft)),
            0,
            "the NFT's zero-transfer-token balance leaves the account"
        );
        assertEq(
            zeroTransferToken.totalSupply(),
            0,
            "the zero-address destination permanently destroys the balance"
        );
    }

    function test_U03F2f07_Control_ValidDestinationReceivesBalance() public {
        address[] memory tokens = new address[](1);
        tokens[0] = address(zeroTransferToken);

        vm.prank(accountOwner);
        nft.withdrawBalancesTo(tokens, recipient);

        assertEq(
            zeroTransferToken.balanceOf(recipient),
            1_000,
            "a valid destination receives the full NFT balance"
        );
        assertEq(
            zeroTransferToken.totalSupply(),
            1_000,
            "a valid destination does not burn supply"
        );
    }

    function test_U03F2f07_Control_StandardTokenRejectsZeroDestination()
        public
    {
        address[] memory tokens = new address[](1);
        tokens[0] = address(standardToken);

        vm.prank(accountOwner);
        vm.expectRevert("ERC20: transfer to the zero address");
        nft.withdrawBalancesTo(tokens, address(0));

        assertEq(
            standardToken.balanceOf(address(nft)),
            1_000,
            "the standard token's zero-address guard leaves the balance in place"
        );
    }
}
