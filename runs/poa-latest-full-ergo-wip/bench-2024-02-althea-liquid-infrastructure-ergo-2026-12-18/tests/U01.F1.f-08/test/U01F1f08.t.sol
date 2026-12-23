// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U01F1f08Test is Test {
    uint256 internal constant BLOCK_GAS_LIMIT = 30_000_000;
    uint256 internal constant LARGE_LIST = 20_000;

    LiquidInfrastructureERC20 internal erc;
    address internal manager = makeAddr("manager");

    function _deployAndGrow(uint256 fillerEntries)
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

        // Repeated owner additions are accepted even for the same NFT. Put
        // the target in the final slot so its direct release scans every entry.
        for (uint256 i = 0; i < fillerEntries; i++) {
            erc.addManagedNFT(address(filler));
        }
        erc.addManagedNFT(address(target));
    }

    function _releaseWithBlockGas(LiquidInfrastructureNFT nft)
        internal
        returns (bool ok, bytes memory result)
    {
        return address(erc).call{gas: BLOCK_GAS_LIMIT}(
            abi.encodeWithSelector(
                erc.releaseManagedNFT.selector,
                address(nft),
                manager
            )
        );
    }

    function test_U01F1f08_TailReleaseExceedsBlockGasInLargeManagedList()
        public
    {
        vm.pauseGasMetering();
        (LiquidInfrastructureNFT filler, LiquidInfrastructureNFT target) =
            _deployAndGrow(LARGE_LIST);
        vm.resumeGasMetering();

        assertEq(erc.ManagedNFTs(LARGE_LIST), address(target));
        assertEq(erc.ManagedNFTs(LARGE_LIST - 1), address(filler));

        (bool directOk, bytes memory directResult) =
            _releaseWithBlockGas(target);
        assertFalse(directOk, "tail release fits in a 30m-gas block");
        assertEq(directResult.length, 0, "not an out-of-gas revert");
        assertEq(
            target.ownerOf(target.AccountId()),
            address(erc),
            "failed release rolled back the NFT transfer"
        );
        assertEq(
            erc.ManagedNFTs(LARGE_LIST),
            address(target),
            "failed release did not remove the tail entry"
        );

        // The scan exits at the first match. Releasing the leading entry is
        // cheap and moves the tail target into slot zero, but it also releases
        // custody of that other NFT before the desired release can succeed.
        (bool leadingOk, ) = _releaseWithBlockGas(filler);
        assertTrue(leadingOk, "leading entry should be releasable");
        assertEq(erc.ManagedNFTs(0), address(target));

        (bool movedTargetOk, ) = _releaseWithBlockGas(target);
        assertTrue(movedTargetOk, "target should release from slot zero");
        assertEq(
            target.ownerOf(target.AccountId()),
            manager,
            "target custody reaches the manager only after the extra release"
        );
    }

    function test_U01F1f08_Control_TailReleaseWithSmallManagedList() public {
        (LiquidInfrastructureNFT filler, LiquidInfrastructureNFT target) =
            _deployAndGrow(3);
        assertEq(erc.ManagedNFTs(3), address(target));

        (bool ok, ) = _releaseWithBlockGas(target);
        assertTrue(ok, "ordinary tail release should succeed");
        assertEq(
            target.ownerOf(target.AccountId()),
            manager,
            "manager receives the Account NFT"
        );
        assertEq(erc.ManagedNFTs(0), address(filler));
        assertEq(erc.ManagedNFTs(1), address(filler));
        assertEq(
            erc.ManagedNFTs(2),
            address(filler),
            "only the tail target was removed"
        );
    }
}
