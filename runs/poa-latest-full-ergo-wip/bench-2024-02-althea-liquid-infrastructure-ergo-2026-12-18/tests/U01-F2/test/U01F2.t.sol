// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract FalseReturnToken {
    string public name = "False Return Token";
    string public symbol = "FALSE";
    uint8 public decimals = 18;
    mapping(address => uint256) public balanceOf;
    uint256 public totalSupply;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function transfer(address, uint256) external pure returns (bool) {
        return false;
    }
}

contract RevertingToken {
    string public name = "Reverting Token";
    string public symbol = "REVERT";
    uint8 public decimals = 18;
    mapping(address => uint256) public balanceOf;
    uint256 public totalSupply;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function transfer(address, uint256) external pure {
        revert("revenue token transfer disabled");
    }
}

contract U01F2Test is Test {
    TestERC20A internal revenue;
    LiquidInfrastructureNFT internal nft;
    LiquidInfrastructureERC20 internal erc;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal helper = makeAddr("helper");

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
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = helper;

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

    function _managedLength() internal view returns (uint256 length) {
        while (true) {
            try erc.ManagedNFTs(length) returns (address) {
                length++;
            } catch {
                break;
            }
        }
    }

    function _makeDue() internal {
        vm.roll(erc.LastDistribution() + 5);
    }

    function _fundRevenue(uint256 amount) internal {
        revenue.transfer(address(erc), amount);
    }

    function test_RawUnitEntitlementCanZeroOutRealisticRevenue() public {
        erc.mint(bob, 1_000_000 ether);
        _fundRevenue(1_000_000e6);
        _makeDue();

        erc.distribute(1);

        assertEq(revenue.balanceOf(bob), 0, "holder receives no revenue");
        assertEq(
            revenue.balanceOf(address(erc)),
            1_000_000e6,
            "revenue remains trapped"
        );
    }

    function test_ZeroTransferCreatesDuplicateRewardEntries() public {
        vm.prank(helper);
        erc.transfer(bob, 0);
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.transfer(alice, 500);
        _fundRevenue(1000);
        _makeDue();

        erc.distribute(2);

        assertEq(revenue.balanceOf(bob), 1000, "duplicate entries drain the epoch");
        vm.expectRevert();
        erc.distribute(1);
        assertEq(revenue.balanceOf(alice), 0, "later holder cannot be paid");
    }

    function test_ZeroBurnAddsZeroAddressHolderAndApprovalMakesDistributionRevert() public {
        erc.approveHolder(address(0));
        erc.mint(bob, 1000);
        vm.prank(helper);
        erc.burn(0);
        _fundRevenue(1000);
        _makeDue();

        vm.expectRevert();
        erc.distributeToAllHolders();
    }

    function test_ZeroMinimumPeriodPermanentlyBlocksMintAndBurnAfterFirstDistribution() public {
        LiquidInfrastructureERC20 zeroPeriod = _deployInfra(
            0,
            address(revenue),
            address(0)
        );
        zeroPeriod.mint(bob, 1000);
        vm.roll(2);
        zeroPeriod.distribute(1);

        vm.expectRevert("must distribute before minting or burning");
        zeroPeriod.mint(bob, 1);
        vm.prank(bob);
        vm.expectRevert("must distribute before minting or burning");
        zeroPeriod.burn(1);
    }

    function test_FalseReturnTokenPayoutIsSkippedAndEpochCloses() public {
        FalseReturnToken falseToken = new FalseReturnToken();
        LiquidInfrastructureERC20 falseErc = _deployInfra(
            5,
            address(falseToken),
            address(0)
        );
        falseErc.mint(bob, 1000);
        falseToken.mint(address(falseErc), 1000);
        vm.roll(6);

        falseErc.distribute(1);

        assertEq(falseToken.balanceOf(bob), 0, "failed payout is not retried");
        assertEq(falseToken.balanceOf(address(falseErc)), 1000);
        assertFalse(falseErc.LockedForDistribution(), "epoch is marked complete");
        assertEq(falseErc.LastDistribution(), block.number);
    }

    function test_ReleaseUnmanagedNFTSucceedsWithoutRemovingEntry() public {
        LiquidInfrastructureNFT unmanaged = new LiquidInfrastructureNFT("other");
        unmanaged.transferFrom(
            address(this),
            address(erc),
            unmanaged.AccountId()
        );
        uint256 lengthBefore = _managedLength();

        erc.releaseManagedNFT(address(unmanaged), alice);

        assertEq(unmanaged.ownerOf(unmanaged.AccountId()), alice);
        assertEq(_managedLength(), lengthBefore, "managed list unchanged");
    }

    function test_DuplicateManagedNFTLeavesUnremovableBrokenEntry() public {
        erc.addManagedNFT(address(nft));
        erc.releaseManagedNFT(address(nft), alice);

        assertEq(_managedLength(), 1);
        assertEq(erc.ManagedNFTs(0), address(nft));
        vm.expectRevert();
        erc.withdrawFromManagedNFTs(1);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), address(this));
    }

    function test_OneRevertingRevenueTokenBlocksWholeBatch() public {
        RevertingToken bad = new RevertingToken();
        address[] memory tokens = new address[](2);
        tokens[0] = address(revenue);
        tokens[1] = address(bad);
        erc.setDistributableERC20s(tokens);
        erc.mint(bob, 1000);
        _fundRevenue(1000);
        _makeDue();

        vm.expectRevert("revenue token transfer disabled");
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution());

        address[] memory repaired = new address[](1);
        repaired[0] = address(revenue);
        erc.setDistributableERC20s(repaired);
        erc.distribute(1);
        assertEq(revenue.balanceOf(bob), 1000);
    }

    function test_DistributableListCanChangeDuringActiveEpoch() public {
        RevertingToken bad = new RevertingToken();
        erc.mint(bob, 500);
        erc.mint(alice, 500);
        _fundRevenue(1000);
        _makeDue();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution());

        address[] memory expanded = new address[](2);
        expanded[0] = address(revenue);
        expanded[1] = address(bad);
        erc.setDistributableERC20s(expanded);

        vm.expectRevert();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution());

        address[] memory repaired = new address[](1);
        repaired[0] = address(revenue);
        erc.setDistributableERC20s(repaired);
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution());
    }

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

    function test_ConstructorKeepsUnownedManagedNFTWithoutRemovalPath() public {
        LiquidInfrastructureNFT unowned = new LiquidInfrastructureNFT("unowned");
        LiquidInfrastructureERC20 broken = _deployInfra(
            5,
            address(revenue),
            address(unowned)
        );

        vm.expectRevert();
        broken.withdrawFromManagedNFTs(1);
        vm.expectRevert();
        broken.releaseManagedNFT(address(unowned), alice);
        assertEq(unowned.ownerOf(unowned.AccountId()), address(this));
    }

    function test_DuplicateRevenueTokenEntryOvercommitsEpoch() public {
        address[] memory duplicate = new address[](2);
        duplicate[0] = address(revenue);
        duplicate[1] = address(revenue);
        erc.setDistributableERC20s(duplicate);
        erc.mint(bob, 1000);
        _fundRevenue(1000);
        _makeDue();

        vm.expectRevert();
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "revert rolls the epoch back");
    }

    function test_ZeroBurnAppendsZeroAddressToHolderRegistry() public {
        erc.mint(bob, 1000);
        uint256 lengthBefore = uint256(
            vm.load(address(erc), bytes32(uint256(9)))
        );
        assertEq(lengthBefore, 1);

        vm.prank(helper);
        erc.burn(0);

        uint256 lengthAfter = uint256(
            vm.load(address(erc), bytes32(uint256(9)))
        );
        assertEq(lengthAfter, 2, "zero-amount burn appends address(0)");
    }

    function _holdersLength() internal view returns (uint256) {
        return uint256(vm.load(address(erc), bytes32(uint256(9))));
    }

    function _holderAt(uint256 index) internal view returns (address) {
        uint256 dataSlot = uint256(keccak256(abi.encode(uint256(9))));
        return address(uint160(uint256(vm.load(address(erc), bytes32(dataSlot + index)))));
    }

    function _setHolders(address[] memory entries) internal {
        vm.store(address(erc), bytes32(uint256(9)), bytes32(uint256(entries.length)));
        uint256 dataSlot = uint256(keccak256(abi.encode(uint256(9))));
        for (uint256 i = 0; i < entries.length; i++) {
            vm.store(
                address(erc),
                bytes32(dataSlot + i),
                bytes32(uint256(uint160(entries[i])))
            );
        }
    }

    function test_AfterTransferRemovalLeavesStaleEntryThatDuplicatesReentry() public {
        address carol = makeAddr("carol");
        erc.approveHolder(carol);
        erc.mint(alice, 1000);
        erc.mint(bob, 1);

        address[] memory entries = new address[](4);
        entries[0] = alice;
        entries[1] = bob;
        entries[2] = carol;
        entries[3] = alice;
        _setHolders(entries);
        assertEq(_holdersLength(), 4);

        vm.prank(alice);
        erc.transfer(bob, 1000);

        assertEq(erc.balanceOf(alice), 0);
        assertEq(_holdersLength(), 3, "one alice entry survives the swap-pop scan");
        assertEq(_holderAt(0), alice, "the swapped entry at index zero is skipped");
        assertEq(_holderAt(1), bob);
        assertEq(_holderAt(2), carol);

        erc.mint(alice, 1000);
        assertEq(_holdersLength(), 4, "re-entry appends a second alice record");
        assertEq(_holderAt(3), alice);
    }
}
