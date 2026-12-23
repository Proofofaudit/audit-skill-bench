// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract H1FirstPrinciplesL03Test is Test {
    uint256 internal constant BLOCK_GAS_LIMIT = 30_000_000;
    uint256 internal constant DUST = 2;

    LiquidInfrastructureERC20 internal erc;

    function _holder(uint256 index) internal pure returns (address) {
        return address(uint160(0x10000 + index));
    }

    /// @dev One registry entry per distinct approved holder: address(this) plus
    /// holderCount holders. No zero-value transfers or duplicate registrations.
    function _deployAndSeed(uint256 holderCount) internal {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](1);
        approved[0] = address(this);
        address[] memory distributable = new address[](0);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            5,
            distributable
        );
        erc.mint(address(this), DUST * (holderCount + 1));

        for (uint256 i = 0; i < holderCount; i++) {
            address holder = _holder(i);
            erc.approveHolder(holder);
            erc.transfer(holder, DUST);
        }
    }

    function _transferWithBlockGas(
        address from,
        address to,
        uint256 amount
    ) internal returns (bool ok, bytes memory result) {
        vm.prank(from);
        return address(erc).call{gas: BLOCK_GAS_LIMIT}(
            abi.encodeWithSelector(erc.transfer.selector, to, amount)
        );
    }

    function test_H1FirstPrinciplesL03_LastHolderExitRunsOutOfGasAtMainnetBlockLimit() public {
        uint256 holderCount = 20_000;
        vm.pauseGasMetering();
        _deployAndSeed(holderCount);
        vm.resumeGasMetering();

        address victim = _holder(holderCount - 1);
        assertEq(erc.balanceOf(victim), DUST, "victim starts with two units");

        // The victim is the final registry entry, so cleanup scans every entry.
        (bool fullOk, bytes memory fullResult) = _transferWithBlockGas(
            victim,
            address(this),
            DUST
        );
        assertFalse(fullOk, "full exit fits under the mainnet block gas limit");
        assertEq(fullResult.length, 0, "not an out-of-gas revert");
        assertEq(erc.balanceOf(victim), DUST, "failed exit is atomic");

        // Leaving one unit avoids cleanup and therefore succeeds, but the
        // final unit has no exit path at this registry size.
        (bool partialOk, ) = _transferWithBlockGas(victim, address(this), 1);
        assertTrue(partialOk, "partial transfer should avoid cleanup");
        assertEq(erc.balanceOf(victim), 1, "victim is left with one unit");

        (bool lastUnitOk, bytes memory lastUnitResult) = _transferWithBlockGas(
            victim,
            address(this),
            1
        );
        assertFalse(lastUnitOk, "the final unit can exit");
        assertEq(lastUnitResult.length, 0, "not an out-of-gas revert");
        assertEq(erc.balanceOf(victim), 1, "last unit remains locked");
    }

    function test_H1FirstPrinciplesL03_Control_FullExitWithSmallRegistry() public {
        uint256 holderCount = 3;
        vm.pauseGasMetering();
        _deployAndSeed(holderCount);
        vm.resumeGasMetering();

        address victim = _holder(holderCount - 1);
        uint256 ownerBefore = erc.balanceOf(address(this));

        (bool fullOk, ) = _transferWithBlockGas(victim, address(this), DUST);
        assertTrue(fullOk, "ordinary full exit should succeed");
        assertEq(erc.balanceOf(victim), 0, "victim exited");
        assertEq(
            erc.balanceOf(address(this)),
            ownerBefore + DUST,
            "recipient received both units"
        );
    }
}