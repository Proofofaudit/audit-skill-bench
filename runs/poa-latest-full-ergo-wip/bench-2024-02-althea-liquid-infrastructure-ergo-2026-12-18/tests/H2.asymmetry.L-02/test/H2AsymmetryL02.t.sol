// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract H2AsymmetryL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal omittedRevenue;
    TestERC20A internal thresholdRevenue;

    address internal alice = makeAddr("alice"); // equal honest holder
    address internal bob = makeAddr("bob"); // equal honest holder
    address internal keeper = makeAddr("keeper");
    address internal manager = makeAddr("manager");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant OMITTED_REVENUE = 1_000;
    uint256 internal constant THRESHOLD_REVENUE = 400;

    function _oneToken(address token) internal pure returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = token;
    }

    function _twoTokens(address a, address b)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](2);
        tokens[0] = a;
        tokens[1] = b;
    }

    function _deploy(bool thresholdCoversOmitted) internal {
        omittedRevenue = new TestERC20A();
        thresholdRevenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("account");

        address[] memory thresholdTokens = thresholdCoversOmitted
            ? _twoTokens(address(omittedRevenue), address(thresholdRevenue))
            : _oneToken(address(thresholdRevenue));
        uint256[] memory thresholdAmounts = new uint256[](
            thresholdTokens.length
        );
        nft.setThresholds(thresholdTokens, thresholdAmounts);

        address[] memory managed = _oneToken(address(nft));
        address[] memory approved = _twoTokens(alice, bob);
        address[] memory distributable = _twoTokens(
            address(omittedRevenue),
            address(thresholdRevenue)
        );

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );
        nft.transferFrom(address(this), address(erc), nft.AccountId());

        erc.mint(alice, 100);
        erc.mint(bob, 100);

        require(
            omittedRevenue.transfer(address(nft), OMITTED_REVENUE),
            "fund omitted revenue"
        );
        require(
            thresholdRevenue.transfer(address(nft), THRESHOLD_REVENUE),
            "fund threshold revenue"
        );
    }

    function _rollAndDistribute() internal {
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
    }

    function test_H2AsymmetryL02_OmittedRevenueNeverReachesDistribution()
        public
    {
        _deploy(false);

        // The two lists are independent: the omitted token is configured for
        // distribution but absent from the NFT's threshold list.
        (address[] memory thresholdTokens, ) = nft.getThresholds();
        assertEq(thresholdTokens.length, 1, "only one threshold token");
        assertEq(
            thresholdTokens[0],
            address(thresholdRevenue),
            "omitted token is not a threshold"
        );

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();

        assertEq(
            thresholdRevenue.balanceOf(address(nft)),
            0,
            "threshold-listed revenue leaves the NFT"
        );
        assertEq(
            thresholdRevenue.balanceOf(address(erc)),
            THRESHOLD_REVENUE,
            "threshold-listed revenue reaches the ERC20"
        );
        assertEq(
            omittedRevenue.balanceOf(address(nft)),
            OMITTED_REVENUE,
            "omitted revenue stays in the NFT"
        );
        assertEq(
            omittedRevenue.balanceOf(address(erc)),
            0,
            "omitted revenue never reaches the ERC20"
        );

        // The ERC20 owns the AccountId, but a keeper cannot supply the missing
        // token through the NFT's arbitrary-list withdrawal API.
        assertEq(
            nft.ownerOf(nft.AccountId()),
            address(erc),
            "ERC20 holds custody"
        );
        address[] memory arbitrary = _oneToken(address(omittedRevenue));
        vm.prank(keeper);
        vm.expectRevert(
            bytes(
                "caller is not the owner of the Account token and is not approved either"
            )
        );
        nft.withdrawBalancesTo(arbitrary, keeper);

        _rollAndDistribute();

        // Entitlement is snapshotted only from the ERC20's own balances, so the
        // omitted token is excluded from every holder payout.
        assertEq(
            omittedRevenue.balanceOf(address(erc)),
            0,
            "no omitted revenue to distribute"
        );
        assertEq(
            omittedRevenue.balanceOf(alice),
            0,
            "alice receives no omitted revenue"
        );
        assertEq(
            omittedRevenue.balanceOf(bob),
            0,
            "bob receives no omitted revenue"
        );
        assertEq(
            omittedRevenue.balanceOf(address(nft)),
            OMITTED_REVENUE,
            "omitted revenue remains stranded in the NFT"
        );

        // The listed token still behaves normally, isolating the omission.
        assertEq(
            thresholdRevenue.balanceOf(alice),
            THRESHOLD_REVENUE / 2,
            "alice receives her listed-token share"
        );
        assertEq(
            thresholdRevenue.balanceOf(bob),
            THRESHOLD_REVENUE / 2,
            "bob receives his listed-token share"
        );
    }

    function test_H2AsymmetryL02_Control_ThresholdCoversDistributableTokens()
        public
    {
        _deploy(true);

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();

        assertEq(
            omittedRevenue.balanceOf(address(nft)),
            0,
            "all revenue leaves the NFT"
        );
        assertEq(
            omittedRevenue.balanceOf(address(erc)),
            OMITTED_REVENUE,
            "all revenue reaches the ERC20"
        );

        _rollAndDistribute();

        assertEq(
            omittedRevenue.balanceOf(alice),
            OMITTED_REVENUE / 2,
            "alice receives her full share"
        );
        assertEq(
            omittedRevenue.balanceOf(bob),
            OMITTED_REVENUE / 2,
            "bob receives his full share"
        );
        assertEq(
            thresholdRevenue.balanceOf(alice),
            THRESHOLD_REVENUE / 2,
            "alice receives her listed-token share"
        );
        assertEq(
            thresholdRevenue.balanceOf(bob),
            THRESHOLD_REVENUE / 2,
            "bob receives his listed-token share"
        );
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }

    function test_H2AsymmetryL02_Recovery_ReleaseMovesCustodyAndBalance()
        public
    {
        _deploy(false);

        vm.prank(keeper);
        erc.withdrawFromAllManagedNFTs();
        assertEq(
            omittedRevenue.balanceOf(address(nft)),
            OMITTED_REVENUE,
            "managed collection cannot reach the omitted token"
        );

        // The only on-chain recovery is the owner releasing the AccountId,
        // which transfers custody and the accrued balances to the recipient.
        erc.releaseManagedNFT(address(nft), manager);
        assertEq(
            nft.ownerOf(nft.AccountId()),
            manager,
            "custody leaves the ERC20"
        );

        address[] memory arbitrary = _oneToken(address(omittedRevenue));
        vm.prank(manager);
        nft.withdrawBalances(arbitrary);

        assertEq(
            omittedRevenue.balanceOf(manager),
            OMITTED_REVENUE,
            "release recipient receives the omitted revenue"
        );
        assertEq(
            omittedRevenue.balanceOf(address(erc)),
            0,
            "holders still receive nothing without a custody break"
        );
    }
}