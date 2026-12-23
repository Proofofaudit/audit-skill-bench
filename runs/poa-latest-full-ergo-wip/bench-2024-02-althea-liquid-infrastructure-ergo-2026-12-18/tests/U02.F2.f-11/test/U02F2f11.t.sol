// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract U02F2f11Test is Test {
    LiquidInfrastructureERC20 internal erc;

    address internal owner = makeAddr("owner");
    address internal unaccepted = makeAddr("unaccepted");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    function setUp() public {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](0);

        vm.prank(owner);
        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            5,
            distributable
        );
    }

    function test_U02F2f11_TransferToUnacceptedAddressRemovesPriorOwnerControl()
        public
    {
        vm.prank(owner);
        erc.transferOwnership(unaccepted);
        assertEq(erc.owner(), unaccepted, "ownership moves without acceptance");

        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.approveHolder(carol);

        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.mint(alice, 100);

        address[] memory distributable = new address[](0);
        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.setDistributableERC20s(distributable);

        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.transferOwnership(owner);
    }

    function test_U02F2f11_Control_CurrentOwnerCanAdminister() public {
        address[] memory distributable = new address[](2);
        distributable[0] = makeAddr("revenueA");
        distributable[1] = makeAddr("revenueB");

        vm.startPrank(owner);
        erc.approveHolder(carol);
        erc.mint(alice, 100);
        erc.setDistributableERC20s(distributable);
        vm.stopPrank();

        assertEq(erc.owner(), owner, "current owner retains ownership");
        assertTrue(erc.isApprovedHolder(carol), "holder administration works");
        assertEq(erc.balanceOf(alice), 100, "minting works");
    }
}
