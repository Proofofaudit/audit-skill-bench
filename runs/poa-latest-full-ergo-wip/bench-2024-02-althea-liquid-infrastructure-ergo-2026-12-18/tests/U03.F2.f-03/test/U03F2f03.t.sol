// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U03F2F03Test is Test {
    LiquidInfrastructureNFT internal nft;

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f2f03");
    }

    function test_U03F2f03_AccountTokenURIEmpty() public {
        assertEq(nft.ownerOf(nft.AccountId()), address(this), "Account token exists");
        string memory uri = nft.tokenURI(nft.AccountId());
        assertEq(bytes(uri).length, 0, "Account token metadata URI is empty");
        assertTrue(
            keccak256(bytes(uri)) !=
                keccak256(
                    bytes(
                        "althea://liquid-infrastructure-account/althea1u03f2f031"
                    )
                ),
            "Account token does not expose its documented account URI"
        );
    }

    function test_U03F2f03_Control_AccountOwnershipAndCollectionMetadataRemainUsable() public {
        assertEq(nft.ownerOf(nft.AccountId()), address(this), "Account owner");
        assertEq(nft.balanceOf(address(this)), 1, "Account balance");
        assertEq(
            nft.name(),
            "althea://liquid-infrastructure-account/althea1u03f2f03",
            "constructor account URI"
        );
        assertEq(nft.symbol(), "LIA:althea1u03f2f03", "Account symbol");
        assertTrue(
            nft.supportsInterface(type(IERC721Metadata).interfaceId),
            "metadata interface"
        );
    }
}
