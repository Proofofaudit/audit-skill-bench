// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract H1AsymmetryL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob"); // non-holder, permissionless caller

    uint256 internal constant PERIOD = 5;
    uint256 internal constant HOLDERS_SLOT = 9;

    function _deploy() internal returns (LiquidInfrastructureERC20, TestERC20A) {
        TestERC20A token = new TestERC20A();

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](1);
        approved[0] = alice;
        address[] memory distributable = new address[](1);
        distributable[0] = address(token);

        LiquidInfrastructureERC20 deployed = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );
        return (deployed, token);
    }

    function setUp() public {
        (erc, revenue) = _deploy();
        erc.mint(alice, 100);
    }

    function _holdersLength() internal view returns (uint256) {
        return uint256(vm.load(address(erc), bytes32(HOLDERS_SLOT)));
    }

    function _holderAt(uint256 index) internal view returns (address) {
        bytes32 slot = keccak256(abi.encode(HOLDERS_SLOT));
        return address(uint160(uint256(vm.load(address(erc), bytes32(uint256(slot) + index)))));
    }

    function test_H1AsymmetryL02_PermissionlessBurnZeroAppendsZeroAddress() public {
        assertEq(_holdersLength(), 1, "alice is the initial holder");
        assertEq(erc.balanceOf(bob), 0, "bob need not hold any shares");

        vm.startPrank(bob);
        for (uint256 i = 0; i < 5; i++) {
            erc.burn(0);
        }
        vm.stopPrank();

        assertEq(_holdersLength(), 6, "each zero-value burn appends one entry");
        for (uint256 i = 1; i < 6; i++) {
            assertEq(_holderAt(i), address(0), "burn destination was registered as a holder");
        }
    }

    function test_H1AsymmetryL02_NonzeroBurnAlsoAppendsZeroAddress() public {
        assertEq(_holdersLength(), 1, "alice is the initial holder");

        vm.prank(alice);
        erc.burn(1);

        assertEq(erc.balanceOf(alice), 99, "alice remains a holder after a partial burn");
        assertEq(_holdersLength(), 2, "the burn still appends its zero-address destination");
        assertEq(_holderAt(1), address(0), "the appended entry is the zero address");
    }

    function test_H1AsymmetryL02_PollutionIncreasesAllHolderDistributionGas() public {
        for (uint256 i = 0; i < 50; i++) {
            vm.prank(bob);
            erc.burn(0);
        }
        assertEq(_holdersLength(), 51, "fifty permissionless entries were added");

        (LiquidInfrastructureERC20 clean, TestERC20A cleanRevenue) = _deploy();
        clean.mint(alice, 100);
        revenue.transfer(address(erc), 100);
        cleanRevenue.transfer(address(clean), 100);
        vm.roll(erc.LastDistribution() + PERIOD);

        uint256 start = gasleft();
        erc.distributeToAllHolders();
        uint256 pollutedGas = start - gasleft();

        start = gasleft();
        clean.distributeToAllHolders();
        uint256 cleanGas = start - gasleft();

        emit log_named_uint("polluted all-holder distribution gas", pollutedGas);
        emit log_named_uint("clean all-holder distribution gas", cleanGas);
        assertGt(pollutedGas, cleanGas, "zero-address entries increase the all-holder distribution work");
        assertFalse(erc.LockedForDistribution(), "small polluted distribution still completes");
    }
}