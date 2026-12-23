// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U01F2f11Test is Test {
    uint256 internal constant BLOCK_GAS_LIMIT = 30_000_000;
    uint256 internal constant PRECEDING_ENTRIES = 20_000;

    LiquidInfrastructureERC20 internal erc;
    address internal manager = makeAddr("manager");

    function _deployWithManagedList(uint256 precedingEntries)
        internal
        returns (LiquidInfrastructureNFT filler, LiquidInfrastructureNFT target)
    {
        filler = new LiquidInfrastructureNFT("filler-account");
        target = new LiquidInfrastructureNFT("target-account");

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](0);
        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            5,
            distributable
        );

        filler.transferFrom(address(this), address(erc), filler.AccountId());
        target.transferFrom(address(this), address(erc), target.AccountId());

        for (uint256 i = 0; i < precedingEntries; i++) {
            erc.addManagedNFT(address(filler));
        }
        erc.addManagedNFT(address(target));
    }

    function _releaseWithBlockGas(LiquidInfrastructureNFT nft)
        internal
        returns (bool ok)
    {
        (ok, ) = address(erc).call{gas: BLOCK_GAS_LIMIT}(
            abi.encodeWithSelector(
                erc.releaseManagedNFT.selector,
                address(nft),
                manager
            )
        );
    }

    function test_U01F2f11_TailReleaseGasAndLeadingEntryWorkaround() public {
        vm.pauseGasMetering();
        (LiquidInfrastructureNFT filler, LiquidInfrastructureNFT target) =
            _deployWithManagedList(PRECEDING_ENTRIES);
        vm.resumeGasMetering();

        assertEq(erc.ManagedNFTs(PRECEDING_ENTRIES), address(target));
        assertFalse(
            _releaseWithBlockGas(target),
            "tail release unexpectedly fit in 30m gas"
        );
        assertEq(
            target.ownerOf(target.AccountId()),
            address(erc),
            "failed release did not roll back NFT custody"
        );
        assertEq(
            erc.ManagedNFTs(PRECEDING_ENTRIES),
            address(target),
            "failed release removed the tail"
        );

        // A first-match release can move the tail into slot zero, but only by
        // releasing a different NFT from custody first.
        assertTrue(
            _releaseWithBlockGas(filler),
            "leading entry release failed"
        );
        assertEq(erc.ManagedNFTs(0), address(target));
        assertTrue(
            _releaseWithBlockGas(target),
            "target release from slot zero failed"
        );
        assertEq(target.ownerOf(target.AccountId()), manager);
    }

    function test_U01F2f11_Control_SmallTailReleaseSucceeds() public {
        (, LiquidInfrastructureNFT target) = _deployWithManagedList(3);

        assertTrue(
            _releaseWithBlockGas(target),
            "ordinary tail release failed"
        );
        assertEq(target.ownerOf(target.AccountId()), manager);
        vm.expectRevert();
        erc.ManagedNFTs(3);
    }
}