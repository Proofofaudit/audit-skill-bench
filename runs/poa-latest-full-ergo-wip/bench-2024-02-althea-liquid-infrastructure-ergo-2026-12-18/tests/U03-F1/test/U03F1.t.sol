// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract SimpleRevenueToken {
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

contract NoReturnRevenueToken {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address to, uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
    }
}

contract RevertingRevenueToken {
    mapping(address => uint256) public balanceOf;
    bool public revertTransfers;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function setRevertTransfers(bool value) external {
        revertTransfers = value;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(!revertTransfers, "token transfer blocked");
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U03F1Test is Test {
    address internal receiver = makeAddr("receiver");
    address internal attacker = makeAddr("attacker");

    function _nft() internal returns (LiquidInfrastructureNFT) {
        return new LiquidInfrastructureNFT("althea1testaccount");
    }

    function _tokens(address first, address second) internal pure returns (address[] memory tokens) {
        tokens = new address[](2);
        tokens[0] = first;
        tokens[1] = second;
    }

    function test_StandardMultiTokenWithdrawalSucceeds() public {
        LiquidInfrastructureNFT nft = _nft();
        SimpleRevenueToken first = new SimpleRevenueToken();
        SimpleRevenueToken second = new SimpleRevenueToken();
        first.mint(address(nft), 100);
        second.mint(address(nft), 200);

        nft.withdrawBalances(_tokens(address(first), address(second)));

        assertEq(first.balanceOf(address(this)), 100);
        assertEq(second.balanceOf(address(this)), 200);
    }

    function test_NoReturnTokenBlocksWholeWithdrawal() public {
        LiquidInfrastructureNFT nft = _nft();
        NoReturnRevenueToken noReturn = new NoReturnRevenueToken();
        SimpleRevenueToken standard = new SimpleRevenueToken();
        noReturn.mint(address(nft), 100);
        standard.mint(address(nft), 200);

        vm.expectRevert();
        nft.withdrawBalances(_tokens(address(noReturn), address(standard)));

        assertEq(noReturn.balanceOf(address(nft)), 100);
        assertEq(standard.balanceOf(address(nft)), 200);
    }

    function test_RevertingTokenBlocksOtherTokenWithdrawal() public {
        LiquidInfrastructureNFT nft = _nft();
        RevertingRevenueToken reverting = new RevertingRevenueToken();
        SimpleRevenueToken standard = new SimpleRevenueToken();
        reverting.mint(address(nft), 100);
        standard.mint(address(nft), 200);
        reverting.setRevertTransfers(true);

        vm.expectRevert(bytes("token transfer blocked"));
        nft.withdrawBalances(_tokens(address(reverting), address(standard)));

        assertEq(reverting.balanceOf(address(nft)), 100);
        assertEq(standard.balanceOf(address(nft)), 200);
    }

    function test_NonContractThresholdEntryBlocksManagedWithdrawal() public {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](0);
        LiquidInfrastructureERC20 erc20 = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            1,
            distributable
        );
        LiquidInfrastructureNFT nft = _nft();
        SimpleRevenueToken standard = new SimpleRevenueToken();
        standard.mint(address(nft), 500);

        address[] memory thresholds = _tokens(address(0), address(standard));
        uint256[] memory amounts = new uint256[](2);
        nft.setThresholds(thresholds, amounts);
        nft.transferFrom(address(this), address(erc20), 1);
        erc20.addManagedNFT(address(nft));

        vm.expectRevert();
        erc20.withdrawFromAllManagedNFTs();

        assertEq(standard.balanceOf(address(nft)), 500);
    }

    function test_transferFromUsesSameApprovalGuardAsSafeTransfer() public {
        LiquidInfrastructureNFT plain = _nft();
        LiquidInfrastructureNFT safe = _nft();
        bytes memory unauthorized = bytes("ERC721: transfer caller is not owner nor approved");

        vm.prank(attacker);
        vm.expectRevert(unauthorized);
        plain.transferFrom(address(this), receiver, 1);

        vm.prank(attacker);
        vm.expectRevert(unauthorized);
        safe.safeTransferFrom(address(this), receiver, 1);

        plain.approve(attacker, 1);
        safe.approve(attacker, 1);

        vm.prank(attacker);
        plain.transferFrom(address(this), receiver, 1);
        vm.prank(attacker);
        safe.safeTransferFrom(address(this), receiver, 1);

        assertEq(plain.ownerOf(1), receiver);
        assertEq(safe.ownerOf(1), receiver);
    }
}
