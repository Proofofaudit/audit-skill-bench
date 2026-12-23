// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract RevenueToken {
    mapping(address => uint256) public balanceOf;

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract NoManagementSink {
    // Deliberately has no ERC721 receiver, approval or withdrawal logic.
}

contract U03F2F04Test is Test {
    LiquidInfrastructureNFT internal nft;
    RevenueToken internal token;
    NoManagementSink internal sink;
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f2f04");
        token = new RevenueToken();
        sink = new NoManagementSink();
        token.seed(address(nft), 1_000);
    }

    function _one(address tokenAddress)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](1);
        tokens[0] = tokenAddress;
    }

    function test_U03F2f04_TransferFromLocksNftAndRevenueInNonReceiver()
        public
    {
        nft.transferFrom(address(this), address(sink), 1);

        assertEq(nft.ownerOf(1), address(sink), "NFT moved to the sink");
        assertEq(token.balanceOf(address(nft)), 1_000, "revenue stays in NFT");

        vm.expectRevert();
        nft.transferFrom(address(sink), address(this), 1);

        (bool transferOk, ) = address(sink).call(
            abi.encodeWithSignature(
                "transferFrom(address,address,uint256)",
                address(sink),
                address(this),
                1
            )
        );
        assertFalse(transferOk, "sink has no way to move the NFT");

        vm.expectRevert(
            "caller is not the owner of the Account token and is not approved either"
        );
        nft.withdrawBalancesTo(_one(address(token)), recipient);

        (bool withdrawOk, ) = address(sink).call(
            abi.encodeWithSignature(
                "withdrawBalancesTo(address[],address)",
                _one(address(token)),
                recipient
            )
        );
        assertFalse(withdrawOk, "sink has no way to withdraw revenue");

        assertEq(nft.ownerOf(1), address(sink), "NFT remains locked");
        assertEq(token.balanceOf(address(nft)), 1_000, "revenue remains locked");
        assertEq(token.balanceOf(recipient), 0, "recipient receives nothing");
    }

    function test_U03F2f04_Control_SafeTransferFromRevertsForNonReceiver()
        public
    {
        vm.expectRevert();
        nft.safeTransferFrom(address(this), address(sink), 1);

        assertEq(nft.ownerOf(1), address(this), "safe transfer keeps NFT");
        nft.withdrawBalancesTo(_one(address(token)), recipient);
        assertEq(token.balanceOf(recipient), 1_000, "owner can still withdraw");
    }
}