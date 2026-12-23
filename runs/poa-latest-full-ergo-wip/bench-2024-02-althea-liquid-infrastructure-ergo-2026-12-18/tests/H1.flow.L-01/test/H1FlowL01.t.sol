// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H1FlowL01Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nftA;
    LiquidInfrastructureNFT internal nftB;
    LiquidInfrastructureNFT internal nftC;
    LiquidInfrastructureNFT internal nftD;
    LiquidInfrastructureNFT internal nftE;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant A_REVENUE = 100;
    uint256 internal constant B_REVENUE = 200;
    uint256 internal constant C_REVENUE = 300;
    uint256 internal constant D_REVENUE = 400;
    uint256 internal constant E_REVENUE = 500;
    uint256 internal constant STUCK_REVENUE = 1200;

    function _newManagedNFT(string memory name)
        internal
        returns (LiquidInfrastructureNFT nft)
    {
        nft = new LiquidInfrastructureNFT(name);
        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(tokens, amounts);
    }

    function _fund(LiquidInfrastructureNFT nft, uint256 amount) internal {
        require(revenue.transfer(address(nft), amount), "fund NFT revenue");
    }

    function _releaseAandB() internal {
        erc.releaseManagedNFT(address(nftA), manager);
        erc.releaseManagedNFT(address(nftB), manager);
        assertEq(nftA.ownerOf(nftA.AccountId()), manager);
        assertEq(nftB.ownerOf(nftB.AccountId()), manager);
        // [A,B,C,D,E] -> [E,B,C,D] -> [E,D,C]: length 3, cursor still 4.
        assertEq(erc.ManagedNFTs(0), address(nftE));
        assertEq(erc.ManagedNFTs(1), address(nftD));
        assertEq(erc.ManagedNFTs(2), address(nftC));
        vm.expectRevert();
        erc.ManagedNFTs(3);
    }

    function setUp() public {
        revenue = new TestERC20A();
        nftA = _newManagedNFT("account-a");
        nftB = _newManagedNFT("account-b");
        nftC = _newManagedNFT("account-c");
        nftD = _newManagedNFT("account-d");
        nftE = _newManagedNFT("account-e");

        address[] memory managed = new address[](5);
        managed[0] = address(nftA);
        managed[1] = address(nftB);
        managed[2] = address(nftC);
        managed[3] = address(nftD);
        managed[4] = address(nftE);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = address(revenue);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );
        nftA.transferFrom(address(this), address(erc), nftA.AccountId());
        nftB.transferFrom(address(this), address(erc), nftB.AccountId());
        nftC.transferFrom(address(this), address(erc), nftC.AccountId());
        nftD.transferFrom(address(this), address(erc), nftD.AccountId());
        nftE.transferFrom(address(this), address(erc), nftE.AccountId());

        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function test_H1FlowL01_CursorAboveShortenedArrayHaltsCollectionAndEpoch()
        public
    {
        _fund(nftA, A_REVENUE);
        _fund(nftB, B_REVENUE);
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        _fund(nftE, E_REVENUE);

        // Four of five NFTs are collected; nextWithdrawal == 4, length == 5.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(4);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE,
            "the first four NFTs were collected"
        );
        assertEq(revenue.balanceOf(address(nftE)), E_REVENUE);

        // Routine owner releases shorten the array to 3 but leave cursor 4.
        _releaseAandB();

        // The three remaining NFTs hold 1200 units of revenue.
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        assertEq(revenue.balanceOf(address(nftC)), C_REVENUE);
        assertEq(revenue.balanceOf(address(nftD)), D_REVENUE);
        assertEq(revenue.balanceOf(address(nftE)), E_REVENUE);

        // limit == min(numWithdrawals + 4, 3) == 3 and i starts at 4, so the
        // loop is empty. nextWithdrawal stays 4 and 4 == 3 never resets it.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(4);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE,
            "no remaining NFT can be collected"
        );
        assertEq(revenue.balanceOf(address(nftC)), C_REVENUE);
        assertEq(revenue.balanceOf(address(nftD)), D_REVENUE);
        assertEq(revenue.balanceOf(address(nftE)), E_REVENUE);

        // The all-NFT helper is equally stuck, and repeated calls do not
        // advance the cursor or collect anything.
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE,
            "repeated withdrawals stay stuck"
        );

        // The completed epoch snapshots only the earlier 1000 units, so each
        // equal holder receives 500 instead of the 1100 a full collection pays.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 500, "alice misses the stuck revenue");
        assertEq(revenue.balanceOf(bob), 500, "bob misses the stuck revenue");
        assertEq(
            revenue.balanceOf(address(nftC)) +
                revenue.balanceOf(address(nftD)) +
                revenue.balanceOf(address(nftE)),
            STUCK_REVENUE,
            "the remaining revenue stays outside the epoch"
        );
    }

    function test_H1FlowL01_Control_ZeroCursorSurvivesTheSameReleases() public {
        _fund(nftA, A_REVENUE);
        _fund(nftB, B_REVENUE);
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        _fund(nftE, E_REVENUE);

        // Complete the first cycle so the cursor is back at zero.
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE + E_REVENUE,
            "the complete first cycle is collected"
        );

        _releaseAandB();
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        _fund(nftE, E_REVENUE);

        // With the cursor at zero, the same shortened array is fully walked.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(3);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE + E_REVENUE +
                STUCK_REVENUE,
            "all remaining revenue is collected"
        );
        assertEq(revenue.balanceOf(address(nftC)), 0);
        assertEq(revenue.balanceOf(address(nftD)), 0);
        assertEq(revenue.balanceOf(address(nftE)), 0);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        // 2700 / 200 whole units of entitlement per share.
        assertEq(revenue.balanceOf(alice), 1300, "alice receives her full share");
        assertEq(revenue.balanceOf(bob), 1300, "bob receives her full share");
    }

    function test_H1FlowL01_Recovery_AddingOneNFTRestoresCollection() public {
        _fund(nftA, A_REVENUE);
        _fund(nftB, B_REVENUE);
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        _fund(nftE, E_REVENUE);
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(4);
        _releaseAandB();
        _fund(nftC, C_REVENUE);
        _fund(nftD, D_REVENUE);
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE,
            "collection is stuck before recovery"
        );

        // The owner can restore the cursor by growing the array back to the
        // cursor value: one empty call hits nextWithdrawal == length and
        // resets it, then normal collection resumes.
        LiquidInfrastructureNFT nftF = _newManagedNFT("account-f");
        nftF.transferFrom(address(this), address(erc), nftF.AccountId());
        erc.addManagedNFT(address(nftF));

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE,
            "the reset call itself collects nothing"
        );

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE + D_REVENUE + STUCK_REVENUE,
            "collection resumes after the cursor reset"
        );
        assertEq(revenue.balanceOf(address(nftC)), 0);
        assertEq(revenue.balanceOf(address(nftD)), 0);
        assertEq(revenue.balanceOf(address(nftE)), 0);
    }
}