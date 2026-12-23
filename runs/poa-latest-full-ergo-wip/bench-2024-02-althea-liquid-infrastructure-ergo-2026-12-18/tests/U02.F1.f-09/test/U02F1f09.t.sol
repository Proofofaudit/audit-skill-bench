// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";
import "contracts/TestERC20B.sol";

/// @notice U02.F1.f-09: setDistributableERC20s replaces the full revenue-token
///         list while emitting no configuration event.
contract U02F1f09Test is Test {
    uint256 private constant DISTRIBUTABLE_ERC20S_SLOT = 7;

    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;
    TestERC20B internal replacementRevenue;

    function setUp() public {
        revenue = new TestERC20A();
        replacementRevenue = new TestERC20B();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](1);
        distributable[0] = address(revenue);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            1,
            distributable
        );
    }

    function _storedDistributableERC20s()
        internal
        view
        returns (address[] memory tokens)
    {
        uint256 length = uint256(
            vm.load(
                address(erc),
                bytes32(DISTRIBUTABLE_ERC20S_SLOT)
            )
        );
        tokens = new address[](length);
        uint256 base = uint256(
            keccak256(abi.encode(DISTRIBUTABLE_ERC20S_SLOT))
        );
        for (uint256 i = 0; i < length; i++) {
            tokens[i] = address(
                uint160(
                    uint256(vm.load(address(erc), bytes32(base + i)))
                )
            );
        }
    }

    function test_U02F1f09_DistributableTokenSetterEmitsNoLogs() public {
        address[] memory replacement = new address[](2);
        replacement[0] = address(revenue);
        replacement[1] = address(replacementRevenue);

        vm.recordLogs();
        erc.setDistributableERC20s(replacement);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertEq(logs.length, 0, "setDistributableERC20s emits no log");

        address[] memory stored = _storedDistributableERC20s();
        assertEq(stored.length, 2, "replacement list replaces the old list");
        assertEq(stored[0], address(revenue), "first token is stored");
        assertEq(
            stored[1],
            address(replacementRevenue),
            "second token is stored"
        );
    }

    function test_U02F1f09_Control_DistributableTokenSetterStillUpdatesStorage()
        public
    {
        address[] memory replacement = new address[](1);
        replacement[0] = address(replacementRevenue);

        erc.setDistributableERC20s(replacement);

        address[] memory stored = _storedDistributableERC20s();
        assertEq(stored.length, 1, "replacement list is stored");
        assertEq(
            stored[0],
            address(replacementRevenue),
            "new revenue token is stored"
        );
    }
}