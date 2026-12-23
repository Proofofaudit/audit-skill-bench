// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/AuditMocks.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U03F1f01Test is Test {
    NoReturnERC20 internal noReturn;
    TestERC20A internal standard;
    LiquidInfrastructureNFT internal nft;
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        noReturn = new NoReturnERC20();
        standard = new TestERC20A();
        nft = new LiquidInfrastructureNFT("althea1u03f1f01");

        noReturn.transfer(address(nft), 100);
        standard.transfer(address(nft), 200);
    }

    function _tokens(address first, address second)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](2);
        tokens[0] = first;
        tokens[1] = second;
    }

    function test_U03F1f01_NoReturnTransferItselfSucceeds() public {
        (bool ok, bytes memory data) = address(noReturn).call(
            abi.encodeWithSignature(
                "transfer(address,uint256)",
                recipient,
                40
            )
        );

        assertTrue(ok, "the token's transfer logic succeeds");
        assertEq(data.length, 0, "the successful transfer returns no bool");
        assertEq(noReturn.balanceOf(recipient), 40);
    }

    function test_U03F1f01_NoReturnAbiDecodeRollsBackEarlierTokenTransfer()
        public
    {
        address[] memory tokens = _tokens(
            address(standard),
            address(noReturn)
        );
        uint256 ownerStandardBefore = standard.balanceOf(address(this));
        uint256 ownerNoReturnBefore = noReturn.balanceOf(address(this));

        vm.expectRevert();
        nft.withdrawBalances(tokens);

        assertEq(
            standard.balanceOf(address(nft)),
            200,
            "the earlier standard-token transfer was rolled back"
        );
        assertEq(
            noReturn.balanceOf(address(nft)),
            100,
            "the no-return token remains in the NFT"
        );
        assertEq(standard.balanceOf(address(this)), ownerStandardBefore);
        assertEq(noReturn.balanceOf(address(this)), ownerNoReturnBefore);
    }

    function test_U03F1f01_Control_StandardTokenListWithdraws() public {
        address[] memory tokens = new address[](1);
        tokens[0] = address(standard);
        uint256 ownerBefore = standard.balanceOf(address(this));

        nft.withdrawBalances(tokens);

        assertEq(standard.balanceOf(address(nft)), 0);
        assertEq(standard.balanceOf(address(this)), ownerBefore + 200);
    }

    function test_U03F1f01_NoReturnEntryBlocksManagedCollection() public {
        address[] memory empty = new address[](0);
        address[] memory approved = new address[](1);
        approved[0] = address(this);
        LiquidInfrastructureERC20 erc20 = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            empty,
            approved,
            1,
            empty
        );
        LiquidInfrastructureNFT managedNft = new LiquidInfrastructureNFT(
            "althea1u03f1f01managed"
        );
        standard.transfer(address(managedNft), 200);
        noReturn.transfer(address(managedNft), 100);

        address[] memory thresholds = _tokens(
            address(standard),
            address(noReturn)
        );
        uint256[] memory amounts = new uint256[](2);
        managedNft.setThresholds(thresholds, amounts);
        managedNft.transferFrom(address(this), address(erc20), 1);
        erc20.addManagedNFT(address(managedNft));

        vm.expectRevert();
        erc20.withdrawFromAllManagedNFTs();

        assertEq(standard.balanceOf(address(managedNft)), 200);
        assertEq(noReturn.balanceOf(address(managedNft)), 100);
        assertEq(standard.balanceOf(address(erc20)), 0);
    }
}
