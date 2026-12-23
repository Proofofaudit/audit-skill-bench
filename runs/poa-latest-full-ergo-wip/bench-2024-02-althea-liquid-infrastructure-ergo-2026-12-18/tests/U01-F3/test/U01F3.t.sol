// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";
import "contracts/AuditMocks.sol";

contract NoReceiver {
    // Deliberately no onERC721Received and no way to move an NFT.
}

contract U01F3Test is Test {
    TestERC20A internal revenue;
    LiquidInfrastructureNFT internal nft;
    LiquidInfrastructureERC20 internal erc;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal helper = makeAddr("helper");
    address internal mallory = makeAddr("mallory");

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("account");
        erc = _deployInfra(5, address(revenue), address(nft));
        nft.transferFrom(address(this), address(erc), nft.AccountId());
    }

    function _deployInfra(
        uint256 minPeriod,
        address revenueToken,
        address managedNft
    ) internal returns (LiquidInfrastructureERC20) {
        address[] memory approved = new address[](4);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = helper;
        approved[3] = mallory;

        address[] memory managed = new address[](managedNft == address(0) ? 0 : 1);
        if (managedNft != address(0)) {
            managed[0] = managedNft;
        }

        address[] memory distributable = new address[](1);
        distributable[0] = revenueToken;

        return
            new LiquidInfrastructureERC20(
                "Liquid Infrastructure",
                "LIQ",
                managed,
                approved,
                minPeriod,
                distributable
            );
    }

    function _makeDue() internal {
        vm.roll(erc.LastDistribution() + 5);
    }

    function _makeDueFor(LiquidInfrastructureERC20 token) internal {
        vm.roll(token.LastDistribution() + 5);
    }

    function _fundRevenue(uint256 amount) internal {
        revenue.transfer(address(erc), amount);
    }

    function _holdersLength() internal view returns (uint256) {
        return uint256(vm.load(address(erc), bytes32(uint256(9))));
    }

    function _holderAt(uint256 index) internal view returns (address) {
        uint256 dataSlot = uint256(keccak256(abi.encode(uint256(9))));
        return address(uint160(uint256(vm.load(address(erc), bytes32(dataSlot + index)))));
    }

    // ---- guard-gap evidence ----

    function test_GuardBurnAndDistributeCompletesEpochBeforeBurn() public {
        erc.mint(bob, 1000);
        _fundRevenue(1000);
        _makeDue();

        vm.prank(bob);
        erc.burnAndDistribute(400);

        assertEq(erc.balanceOf(bob), 600);
        assertEq(erc.LastDistribution(), block.number);
        assertFalse(erc.LockedForDistribution());
    }

    function test_BurnAndDistributePermissionlessButMintAndDistributeOnlyOwner() public {
        erc.mint(bob, 1000);
        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(alice, 1);

        vm.prank(bob);
        erc.burnAndDistribute(100);
        assertEq(erc.balanceOf(bob), 900);
    }

    function test_GuardBurnFromAndDistributeCompletesEpochAndUsesAllowance() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.approve(alice, 400);
        _fundRevenue(1000);
        _makeDue();

        vm.prank(alice);
        erc.burnFromAndDistribute(bob, 400);

        assertEq(erc.balanceOf(bob), 600);
        assertEq(erc.allowance(bob, alice), 0);
        assertEq(erc.LastDistribution(), block.number);
        assertFalse(erc.LockedForDistribution());
    }

    function test_BurnFromAndDistributePermissionlessWithAllowanceButMintAndDistributeOnlyOwner() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.approve(alice, 100);

        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(alice, 1);
        vm.prank(alice);
        erc.burnFromAndDistribute(bob, 100);
        assertEq(erc.balanceOf(bob), 900);
    }

    function test_DistributeToAllHoldersCannotBypassDueCheckWithHolders() public {
        erc.mint(bob, 1000);
        uint256 before = erc.LastDistribution();
        vm.roll(before + 4);

        vm.prank(alice);
        vm.expectRevert("MinDistributionPeriod not met");
        erc.distributeToAllHolders();
        assertEq(erc.LastDistribution(), before);
    }

    function test_DirectDistributePermissionlessWhileMintAndDistributeOnlyOwner() public {
        erc.mint(bob, 1000);
        _makeDue();

        vm.prank(alice);
        erc.distribute(1);
        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(alice, 1);
    }

    function test_DistributeAllPermissionlessWhileMintAndDistributeOnlyOwner() public {
        erc.mint(bob, 1000);
        _makeDue();

        vm.prank(alice);
        erc.distributeToAllHolders();
        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(alice, 1);
    }

    function test_ReleaseNFTOnlyOwnerWhileOrdinaryTransferPermissionless() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.transfer(alice, 100);
        assertEq(erc.balanceOf(alice), 100);

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), alice);
    }

    function test_ReleaseNFTOnlyOwnerWhileTransferFromUsesAllowance() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.approve(alice, 100);
        vm.prank(alice);
        erc.transferFrom(bob, alice, 100);
        assertEq(erc.balanceOf(alice), 100);

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), alice);
    }

    function test_ReleaseNFTOnlyOwnerWhileWithdrawAllPermissionless() public {
        vm.prank(alice);
        erc.withdrawFromAllManagedNFTs();

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), alice);
    }

    function test_ReleaseNFTOnlyOwnerWhilePartialWithdrawPermissionless() public {
        vm.prank(alice);
        erc.withdrawFromManagedNFTs(1);

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), alice);
    }

    // ---- intent and specification findings ----

    function test_ZeroAmountBurnsAppendUnremovableZeroHoldersWithoutAllowance() public {
        erc.mint(bob, 1000);
        assertEq(_holdersLength(), 1);

        vm.prank(helper);
        erc.burn(0);
        assertEq(_holdersLength(), 2);
        assertEq(_holderAt(1), address(0));

        vm.prank(mallory);
        erc.burnFrom(bob, 0);
        assertEq(_holdersLength(), 3);
        assertEq(_holderAt(2), address(0));

        erc.mint(bob, 0);
        assertEq(_holdersLength(), 2, "swap-and-pop cleanup leaves one zero behind");
        assertEq(_holderAt(1), address(0));
        erc.mint(bob, 0);
        assertEq(_holdersLength(), 1, "a second mint clears the remaining zero");
        assertEq(_holderAt(0), bob);
    }

    function test_NoReturnRevenueTokenBlocksDistribution() public {
        NoReturnERC20 noReturn = new NoReturnERC20();
        LiquidInfrastructureERC20 target = _deployInfra(5, address(noReturn), address(0));
        target.mint(bob, 1000);
        noReturn.transfer(address(target), 3000);
        _makeDueFor(target);

        vm.expectRevert();
        target.distribute(1);
        assertFalse(target.LockedForDistribution(), "the epoch cannot even start");

        revenue.transfer(address(target), 3000);
        address[] memory replacement = new address[](1);
        replacement[0] = address(revenue);
        target.setDistributableERC20s(replacement);
        target.distribute(1);

        assertEq(revenue.balanceOf(bob), 3000);
        assertFalse(target.LockedForDistribution());
    }

    function test_ReleaseTransfersAccruedRevenueToNewOwner() public {
        revenue.transfer(address(nft), 5000);
        erc.mint(bob, 1000);

        erc.releaseManagedNFT(address(nft), alice);

        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        vm.prank(alice);
        nft.withdrawBalances(tokens);
        assertEq(revenue.balanceOf(alice), 5000, "new NFT owner takes accrued revenue");

        _makeDue();
        erc.distribute(1);
        assertEq(revenue.balanceOf(bob), 0, "share holders receive none of it");
    }

    function test_ManagedThresholdListCannotBeUpdatedAndNonThresholdRevenueIsStuck() public {
        revenue.transfer(address(nft), 5000);

        erc.withdrawFromAllManagedNFTs();
        assertEq(revenue.balanceOf(address(nft)), 5000, "threshold list is empty");
        assertEq(revenue.balanceOf(address(erc)), 0);

        address[] memory tokens = new address[](0);
        uint256[] memory amounts = new uint256[](0);
        vm.expectRevert("OwnableApprovable: caller is not owner nor approved");
        nft.setThresholds(tokens, amounts);
    }

    function test_BlocklistedRecipientStopsEpochUntilDisapproved() public {
        BlacklistERC20 blockedToken = new BlacklistERC20();
        LiquidInfrastructureERC20 target = _deployInfra(5, address(blockedToken), address(0));
        target.mint(bob, 1000);
        target.mint(alice, 2000);
        blockedToken.transfer(address(target), 3000);
        blockedToken.setBlacklist(bob, true);
        _makeDueFor(target);

        vm.expectRevert("blacklisted");
        target.distribute(1);

        target.disapproveHolder(bob);
        target.distribute(1);
        target.distribute(1);

        assertEq(blockedToken.balanceOf(alice), 2000);
        assertEq(blockedToken.balanceOf(bob), 0, "revoked recipient forfeits the epoch");
        assertFalse(target.LockedForDistribution());
    }

    function test_ReleaseToContractWithoutReceiverKeepsNFT() public {
        NoReceiver sink = new NoReceiver();
        erc.releaseManagedNFT(address(nft), address(sink));

        assertEq(nft.ownerOf(nft.AccountId()), address(sink));
        vm.expectRevert();
        erc.ManagedNFTs(0);
    }
}