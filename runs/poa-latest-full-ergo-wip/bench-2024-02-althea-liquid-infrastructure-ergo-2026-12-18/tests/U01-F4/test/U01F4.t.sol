// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract ZeroAmountRevertingERC20 {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(amount > 0, "zero amount");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U01F4Test is Test {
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

        address[] memory managed = new address[](1);
        managed[0] = address(nft);
        erc = _deployInfra(5, address(revenue), managed);
        nft.transferFrom(address(this), address(erc), nft.AccountId());
    }

    function _deployInfra(
        uint256 minPeriod,
        address revenueToken,
        address[] memory managed
    ) internal returns (LiquidInfrastructureERC20) {
        address[] memory approved = new address[](5);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = helper;
        approved[3] = mallory;
        approved[4] = address(this);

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

    function _newManagedNFT(
        LiquidInfrastructureERC20 infrastructure,
        string memory accountName,
        uint256 fund
    ) internal returns (LiquidInfrastructureNFT) {
        LiquidInfrastructureNFT created = new LiquidInfrastructureNFT(accountName);
        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        created.setThresholds(tokens, amounts);
        if (fund > 0) {
            revenue.transfer(address(created), fund);
        }
        created.transferFrom(address(this), address(infrastructure), created.AccountId());
        infrastructure.addManagedNFT(address(created));
        return created;
    }

    function _makeDue() internal {
        vm.roll(erc.LastDistribution() + 5);
    }

    function _fundRevenue(uint256 amount) internal {
        revenue.transfer(address(erc), amount);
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

    function test_GuardBurnAndDistributePermissionlessMintAndDistributeOwnerOnly() public {
        erc.mint(bob, 1000);

        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(alice, 1);

        vm.prank(bob);
        erc.burnAndDistribute(100);
        assertEq(erc.balanceOf(bob), 900);
    }

    function test_GuardBurnFromAndDistributeCompletesEpochBeforeBurn() public {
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

    function test_GuardBurnFromAndDistributePermissionlessMintAndDistributeOwnerOnly() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.approve(alice, 400);

        vm.prank(alice);
        erc.burnFromAndDistribute(bob, 400);
        assertEq(erc.balanceOf(bob), 600);

        vm.prank(mallory);
        vm.expectRevert();
        erc.mintAndDistribute(bob, 1);
    }

    function test_GuardDistributeToAllHoldersUsesDistributeDueCheck() public {
        erc.mint(bob, 1000);

        vm.prank(alice);
        vm.expectRevert(bytes("MinDistributionPeriod not met"));
        erc.distributeToAllHolders();
    }

    function test_GuardDistributePermissionlessMintAndDistributeOwnerOnly() public {
        erc.mint(bob, 1000);
        _fundRevenue(1000);
        _makeDue();

        vm.prank(alice);
        erc.distribute(1);
        assertEq(erc.LastDistribution(), block.number);

        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(bob, 1);
    }

    function test_GuardDistributeToAllPermissionlessMintAndDistributeOwnerOnly() public {
        erc.mint(bob, 1000);
        _fundRevenue(1000);
        _makeDue();

        vm.prank(alice);
        erc.distributeToAllHolders();
        assertEq(erc.LastDistribution(), block.number);

        vm.prank(alice);
        vm.expectRevert();
        erc.mintAndDistribute(bob, 1);
    }

    function test_GuardReleaseNFTOwnerOnlyWhileTransferPermissionless() public {
        erc.mint(bob, 1000);

        vm.prank(bob);
        erc.transfer(alice, 400);
        assertEq(erc.balanceOf(alice), 400);

        vm.prank(bob);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), mallory);
    }

    function test_GuardReleaseNFTOwnerOnlyWhileTransferFromUsesAllowance() public {
        erc.mint(bob, 1000);
        vm.prank(bob);
        erc.approve(alice, 400);

        vm.prank(alice);
        erc.transferFrom(bob, helper, 400);
        assertEq(erc.balanceOf(helper), 400);

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), mallory);
    }

    function test_GuardReleaseNFTOwnerOnlyWhileWithdrawAllPermissionless() public {
        vm.prank(alice);
        erc.withdrawFromAllManagedNFTs();

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), mallory);
    }

    function test_GuardReleaseNFTOwnerOnlyWhilePartialWithdrawPermissionless() public {
        vm.prank(alice);
        erc.withdrawFromManagedNFTs(1);

        vm.prank(alice);
        vm.expectRevert();
        erc.releaseManagedNFT(address(nft), mallory);
    }

    // ---- attacker-profit and edge findings ----

    function test_OwnerMintAndMintAndDistributeHaveNoSupplyCap() public {
        uint256 firstMint = 1_000_000_000 ether;
        erc.mint(address(this), firstMint);
        assertEq(erc.totalSupply(), firstMint);
        assertEq(erc.balanceOf(address(this)), firstMint);

        erc.mint(bob, 1000);
        vm.roll(erc.LastDistribution() + 5);

        uint256 secondMint = 7_000_000_000 ether;
        erc.mintAndDistribute(address(this), secondMint);
        assertEq(erc.totalSupply(), firstMint + 1000 + secondMint);
    }

    function test_ZeroBalanceApprovedHolderFreezesEpochOnZeroRevertToken() public {
        ZeroAmountRevertingERC20 token = new ZeroAmountRevertingERC20();
        LiquidInfrastructureERC20 infrastructure =
            _deployInfra(5, address(token), new address[](0));

        infrastructure.mint(bob, 1000);
        token.mint(address(infrastructure), 1000);

        // No allowance is needed for a zero-value transferFrom; the receiver is
        // still appended because its pre-transfer balance is zero.
        vm.prank(mallory);
        infrastructure.transferFrom(bob, helper, 0);

        vm.roll(infrastructure.LastDistribution() + 5);
        infrastructure.distribute(1);
        assertTrue(infrastructure.LockedForDistribution());

        vm.expectRevert(bytes("zero amount"));
        infrastructure.distribute(1);
        assertTrue(infrastructure.LockedForDistribution());

        vm.prank(bob);
        vm.expectRevert(bytes("distribution in progress"));
        infrastructure.transfer(alice, 1);

        // The owner can skip the zero-balance entry, but only by revoking it.
        infrastructure.disapproveHolder(helper);
        infrastructure.distribute(1);
        assertFalse(infrastructure.LockedForDistribution());
    }

    function test_ReleaseProcessedNFTCanSkipUnprocessedNFTForOneCycle() public {
        LiquidInfrastructureERC20 infrastructure =
            _deployInfra(5, address(revenue), new address[](0));
        LiquidInfrastructureNFT first = _newManagedNFT(infrastructure, "A", 100);
        _newManagedNFT(infrastructure, "B", 100);
        _newManagedNFT(infrastructure, "C", 500);

        infrastructure.withdrawFromManagedNFTs(2);
        assertEq(revenue.balanceOf(address(infrastructure)), 200);

        // Release an already-processed entry. The swap moves unprocessed C
        // into index 0, below the cursor, while nextWithdrawal stays at 2.
        infrastructure.releaseManagedNFT(address(first), alice);
        infrastructure.withdrawFromManagedNFTs(1);
        assertEq(revenue.balanceOf(address(infrastructure)), 200);

        // The reset lets the following cycle reach C.
        infrastructure.withdrawFromManagedNFTs(1);
        assertEq(revenue.balanceOf(address(infrastructure)), 700);
    }
}