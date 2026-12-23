// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract U01F1f09Test is Test {
    LiquidInfrastructureERC20 internal erc;
    address internal alice = makeAddr("alice");

    function setUp() public {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](0);
        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            1,
            distributable
        );
    }

    function test_U01F1f09_AllowlistChangesEmitNoLogs() public {
        vm.recordLogs();
        erc.approveHolder(alice);
        Vm.Log[] memory approvalLogs = vm.getRecordedLogs();

        assertTrue(erc.isApprovedHolder(alice), "approval state changes");
        assertEq(approvalLogs.length, 0, "approveHolder emits no log");

        vm.recordLogs();
        erc.disapproveHolder(alice);
        Vm.Log[] memory disapprovalLogs = vm.getRecordedLogs();

        assertFalse(erc.isApprovedHolder(alice), "disapproval state changes");
        assertEq(disapprovalLogs.length, 0, "disapproveHolder emits no log");
    }

    function test_U01F1f09_Control_AllowlistUpdatesStillWork() public {
        erc.approveHolder(alice);
        assertTrue(erc.isApprovedHolder(alice), "approved holder is recorded");

        erc.disapproveHolder(alice);
        assertFalse(erc.isApprovedHolder(alice), "disapproved holder is cleared");
    }
}
