// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U01F1f12Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nftA;
    LiquidInfrastructureNFT internal nftB;
    LiquidInfrastructureNFT internal nftC;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // equal honest holder
    address internal bob = makeAddr("bob"); // equal honest holder
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant A_REVENUE = 100;
    uint256 internal constant B_REVENUE = 300;
    uint256 internal constant C_REVENUE = 400;

    function _newManagedNFT(string memory name, uint256 funding)
        internal
        returns (LiquidInfrastructureNFT nft)
    {
        nft = new LiquidInfrastructureNFT(name);
        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(tokens, amounts);
        if (funding > 0) {
            require(revenue.transfer(address(nft), funding), "fund NFT");
        }
    }

    function setUp() public {
        revenue = new TestERC20A();
        nftA = _newManagedNFT("account-a", A_REVENUE);
        nftB = _newManagedNFT("account-b", B_REVENUE);
        nftC = _newManagedNFT("account-c", C_REVENUE);

        address[] memory managed = new address[](3);
        managed[0] = address(nftA);
        managed[1] = address(nftB);
        managed[2] = address(nftC);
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

        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function _collectPrefixThenReleaseProcessed() internal {
        // Keeper collects A and B, leaving nextWithdrawal == 2.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(2);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "prefix collection took A and B only"
        );

        // Routine owner releases of the two already-processed NFTs.
        // Swap-and-pop shrinks ManagedNFTs to [C] without touching the cursor.
        erc.releaseManagedNFT(address(nftA), manager);
        assertEq(nftA.ownerOf(nftA.AccountId()), manager);
        assertEq(erc.ManagedNFTs(0), address(nftC));
        erc.releaseManagedNFT(address(nftB), manager);
        assertEq(nftB.ownerOf(nftB.AccountId()), manager);
        assertEq(erc.ManagedNFTs(0), address(nftC), "C remains the sole NFT");
    }

    function test_U01F1f12_ReleaseBelowCursorStrandsWithdrawalForever() public {
        _collectPrefixThenReleaseProcessed();

        // Cursor is 2 while ManagedNFTs.length is 1. limit is the shorter
        // length, i starts at 2, so no NFT is visited and nextWithdrawal is
        // assigned the same out-of-range value; 2 != 1 never resets it.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "empty continuation leaves C's revenue uncollected"
        );
        assertEq(
            revenue.balanceOf(address(nftC)),
            C_REVENUE,
            "C still holds its revenue"
        );

        // The all-managed convenience path is stuck in exactly the same way,
        // and repeated calls never clear the cursor.
        for (uint256 k = 0; k < 3; k++) {
            vm.prank(keeper);
            erc.withdrawFromAllManagedNFTs();
        }
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "no call repairs the out-of-range cursor"
        );

        // The completed epoch snapshots only A and B, so equal honest holders
        // are paid 200 each while C's 400 is excluded.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "alice misses C's share");
        assertEq(revenue.balanceOf(bob), 200, "bob misses C's share");
        assertEq(
            revenue.balanceOf(address(nftC)),
            C_REVENUE,
            "C's 400 is stranded out of the completed epoch"
        );

        // The lock survives later epochs: collection is still a no-op and
        // the next distribution has nothing new to pay.
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "alice receives nothing more in epoch two");
        assertEq(revenue.balanceOf(bob), 200, "bob receives nothing more in epoch two");
        assertEq(
            revenue.balanceOf(address(nftC)),
            C_REVENUE,
            "C revenue remains stranded after another epoch"
        );
    }

    function test_U01F1f12_Control_AddingReplacementNFTRestoresCollection() public {
        _collectPrefixThenReleaseProcessed();

        // The only in-protocol repair is to grow the array back to the stale
        // cursor. One replacement makes length == cursor == 2; the first call
        // executes no body and only then does the equality reset fire.
        LiquidInfrastructureNFT nftD = _newManagedNFT("account-d", 0);
        nftD.transferFrom(address(this), address(erc), nftD.AccountId());
        erc.addManagedNFT(address(nftD));
        assertEq(erc.ManagedNFTs(1), address(nftD));

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE,
            "reset call still does not visit C"
        );

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            revenue.balanceOf(address(erc)),
            A_REVENUE + B_REVENUE + C_REVENUE,
            "collection resumes only after the cursor reset"
        );
        assertEq(revenue.balanceOf(address(nftC)), 0, "C was finally withdrawn");
    }
}