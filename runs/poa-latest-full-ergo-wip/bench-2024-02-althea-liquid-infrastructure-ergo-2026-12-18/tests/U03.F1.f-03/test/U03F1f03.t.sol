// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U03F1F03Test is Test {
    TestERC20A internal healthy;
    LiquidInfrastructureERC20 internal erc20;
    LiquidInfrastructureNFT internal nft;

    address internal nonContract = makeAddr("nonContract");

    function setUp() public {
        healthy = new TestERC20A();
        nft = new LiquidInfrastructureNFT("althea1u03f1f03");
        healthy.transfer(address(nft), 500);

        address[] memory noManaged = new address[](0);
        address[] memory noApproved = new address[](0);
        erc20 = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            noManaged,
            noApproved,
            1,
            noManaged
        );
    }

    function _setThresholds(address[] memory tokens) internal {
        uint256[] memory amounts = new uint256[](tokens.length);
        nft.setThresholds(tokens, amounts);
        nft.transferFrom(address(this), address(erc20), nft.AccountId());
        erc20.addManagedNFT(address(nft));
    }

    function test_U03F1f03_ZeroThresholdBlocksManagedCollection() public {
        address[] memory thresholds = new address[](2);
        thresholds[0] = address(0);
        thresholds[1] = address(healthy);
        _setThresholds(thresholds);

        (address[] memory stored, ) = nft.getThresholds();
        assertEq(stored.length, 2, "the invalid entry is accepted");
        assertEq(stored[0], address(0), "the zero address is stored");

        vm.expectRevert();
        erc20.withdrawFromAllManagedNFTs();

        assertEq(
            healthy.balanceOf(address(nft)),
            500,
            "healthy revenue remains in the managed NFT"
        );
        assertEq(
            healthy.balanceOf(address(erc20)),
            0,
            "the managing ERC20 collects nothing"
        );
    }

    function test_U03F1f03_NonContractEOAThresholdAlsoBlocks() public {
        address[] memory thresholds = new address[](2);
        thresholds[0] = nonContract;
        thresholds[1] = address(healthy);
        _setThresholds(thresholds);

        vm.expectRevert();
        erc20.withdrawFromManagedNFTs(1);

        assertEq(
            healthy.balanceOf(address(nft)),
            500,
            "a codeless non-contract entry also traps healthy revenue"
        );
        assertEq(healthy.balanceOf(address(erc20)), 0);
    }

    function test_U03F1f03_Control_ValidThresholdCollects() public {
        address[] memory thresholds = new address[](1);
        thresholds[0] = address(healthy);
        _setThresholds(thresholds);

        erc20.withdrawFromAllManagedNFTs();

        assertEq(
            healthy.balanceOf(address(erc20)),
            500,
            "the same managed path collects a valid threshold token"
        );
        assertEq(healthy.balanceOf(address(nft)), 0, "the NFT is emptied");
    }
}
