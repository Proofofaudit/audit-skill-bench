// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U03F2F06RevenueToken {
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

contract U03F2F06NoManagementFactory {
    LiquidInfrastructureNFT public nft;

    constructor(string memory accountName) {
        nft = new LiquidInfrastructureNFT(accountName);
    }

    // Deliberately no ERC721 receiver, approval, transfer or withdrawal path.
}

contract U03F2F06Test is Test {
    U03F2F06RevenueToken internal token;
    U03F2F06NoManagementFactory internal factory;
    LiquidInfrastructureNFT internal factoryNft;
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        token = new U03F2F06RevenueToken();
        factory = new U03F2F06NoManagementFactory("althea1u03f2f06factory");
        factoryNft = factory.nft();
        token.seed(address(factoryNft), 1_000);
    }

    function test_U03F2f06_ConstructorMintLocksNftAndRevenueInNoManagementFactory()
        public
    {
        assertEq(
            factoryNft.ownerOf(factoryNft.AccountId()),
            address(factory),
            "constructor minted the Account NFT to the deploying factory"
        );
        assertGt(address(factory).code.length, 0, "factory is a contract");

        (bool transferOk, ) = address(factory).call(
            abi.encodeWithSignature(
                "transferFrom(address,address,uint256)",
                address(factory),
                address(this),
                factoryNft.AccountId()
            )
        );
        assertFalse(transferOk, "factory has no way to move the NFT");

        (bool withdrawOk, ) = address(factory).call(
            abi.encodeWithSignature(
                "withdrawBalancesTo(address[],address)",
                _one(address(token)),
                recipient
            )
        );
        assertFalse(withdrawOk, "factory has no way to withdraw revenue");

        assertEq(
            factoryNft.ownerOf(factoryNft.AccountId()),
            address(factory),
            "NFT remains locked in the factory"
        );
        assertEq(
            token.balanceOf(address(factoryNft)),
            1_000,
            "revenue remains locked in the NFT"
        );
        assertEq(
            token.balanceOf(recipient),
            0,
            "intended recipient receives nothing"
        );
    }

    function test_U03F2f06_Control_ManageableDeployerCanWithdrawRevenue()
        public
    {
        LiquidInfrastructureNFT ownedNft =
            new LiquidInfrastructureNFT("althea1u03f2f06control");
        token.seed(address(ownedNft), 1_000);

        ownedNft.withdrawBalancesTo(_one(address(token)), recipient);

        assertEq(
            token.balanceOf(address(ownedNft)),
            0,
            "managed NFT releases its revenue"
        );
        assertEq(
            token.balanceOf(recipient),
            1_000,
            "normal deployment retains withdrawal control"
        );
    }

    function _one(address tokenAddress)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](1);
        tokens[0] = tokenAddress;
    }
}
