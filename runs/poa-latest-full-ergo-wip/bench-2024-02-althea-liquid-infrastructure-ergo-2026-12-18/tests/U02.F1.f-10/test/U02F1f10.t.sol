// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract U02F1f10Test is Test {
    LiquidInfrastructureERC20 internal erc;

    address internal owner = makeAddr("owner");
    address internal lost = makeAddr("uncontrolled");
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

    function test_U02F1f10_OneStepTransferToUncontrolledAddressLocksAdmin()
        public
    {
        assertEq(erc.owner(), owner, "owner starts with administration");

        // No acceptance transaction from `lost` is possible: transferOwnership
        // writes the new owner immediately.
        vm.prank(owner);
        erc.transferOwnership(lost);
        assertEq(erc.owner(), lost, "unaccepted address becomes owner at once");

        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.approveHolder(carol);

        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.mint(alice, 100);

        address[] memory tokens = new address[](0);
        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.setDistributableERC20s(tokens);

        // The previous owner cannot reverse the transfer.
        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: caller is not the owner"));
        erc.transferOwnership(owner);

        // Administration is exclusively at the unaccepted address.
        vm.prank(lost);
        erc.approveHolder(carol);
        assertTrue(erc.isApprovedHolder(carol), "only the new owner can administer");
    }

    function test_U02F1f10_Control_ZeroAddressTransferRejected() public {
        vm.prank(owner);
        vm.expectRevert(bytes("Ownable: new owner is the zero address"));
        erc.transferOwnership(address(0));
        assertEq(erc.owner(), owner, "zero-address guard leaves owner unchanged");
    }
}
