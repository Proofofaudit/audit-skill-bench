// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

/// @notice A revenue token with a transfer callback, used to exercise the
/// external call in LiquidInfrastructureNFT._withdrawBalancesTo. The callback
/// fires only when the watched managed NFT sends this token to the ERC20, so
/// distribution payouts and test setup transfers cannot reenter.
contract CallbackERC20 is ERC20 {
    uint8 internal constant MODE_NONE = 0;
    uint8 internal constant MODE_WITHDRAW_ALL = 1;
    uint8 internal constant MODE_DISTRIBUTE_ALL = 2;
    uint8 internal constant MODE_DISTRIBUTE_ONE = 3;

    address public watchedNft;
    address public liquidErc20;
    uint8 public mode;
    bool internal callbackActive;

    constructor() ERC20("Callback Revenue", "CBREV") {
        _mint(msg.sender, 1_000_000);
    }

    function configure(address _watchedNft, address _liquidErc20) external {
        watchedNft = _watchedNft;
        liquidErc20 = _liquidErc20;
    }

    function setMode(uint8 newMode) external {
        mode = newMode;
        callbackActive = false;
    }

    function transfer(address to, uint256 amount)
        public
        virtual
        override
        returns (bool)
    {
        bool ok = super.transfer(to, amount);
        if (
            ok &&
            msg.sender == watchedNft &&
            to == liquidErc20 &&
            mode != MODE_NONE &&
            !callbackActive
        ) {
            callbackActive = true;
            uint8 requestedMode = mode;
            mode = MODE_NONE;

            LiquidInfrastructureERC20 erc = LiquidInfrastructureERC20(
                liquidErc20
            );
            if (requestedMode == MODE_WITHDRAW_ALL) {
                erc.withdrawFromAllManagedNFTs();
            } else if (requestedMode == MODE_DISTRIBUTE_ALL) {
                erc.distribute(2);
            } else if (requestedMode == MODE_DISTRIBUTE_ONE) {
                erc.distribute(1);
            }
        }
        return ok;
    }
}

contract H1AsymmetryL09Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft0;
    LiquidInfrastructureNFT internal nft1;
    CallbackERC20 internal callbackRevenue;
    TestERC20A internal plainRevenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant TOKEN_AMOUNT = 1_000;

    function setUp() public {
        callbackRevenue = new CallbackERC20();
        plainRevenue = new TestERC20A();
        nft0 = new LiquidInfrastructureNFT("account-zero");
        nft1 = new LiquidInfrastructureNFT("account-one");

        _configureNft(nft0);
        _configureNft(nft1);

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](2);
        distributable[0] = address(callbackRevenue);
        distributable[1] = address(plainRevenue);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        nft0.transferFrom(address(this), address(erc), nft0.AccountId());
        nft1.transferFrom(address(this), address(erc), nft1.AccountId());
        erc.addManagedNFT(address(nft0));
        erc.addManagedNFT(address(nft1));

        callbackRevenue.configure(address(nft0), address(erc));
        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function _configureNft(LiquidInfrastructureNFT nft) internal {
        address[] memory tokens = new address[](2);
        tokens[0] = address(callbackRevenue);
        tokens[1] = address(plainRevenue);
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 0;
        amounts[1] = 0;
        nft.setThresholds(tokens, amounts);

        require(
            callbackRevenue.transfer(address(nft), TOKEN_AMOUNT),
            "fund callback revenue"
        );
        require(
            plainRevenue.transfer(address(nft), TOKEN_AMOUNT),
            "fund plain revenue"
        );
    }

    function test_H1AsymmetryL09_ReentrantWithdrawCollectsEachBalanceOnce() public {
        // The callback runs after the first NFT's callback-token balance has
        // moved to the ERC20. It reenters withdrawFromAllManagedNFTs while the
        // outer call still has nextWithdrawal == 0.
        callbackRevenue.setMode(1); // MODE_WITHDRAW_ALL

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);

        // The nested call does collect the second NFT early, but a token's
        // balance can only move once: every NFT ends empty and the ERC20 holds
        // exactly one copy of each revenue balance.
        assertEq(callbackRevenue.balanceOf(address(nft0)), 0);
        assertEq(callbackRevenue.balanceOf(address(nft1)), 0);
        assertEq(plainRevenue.balanceOf(address(nft0)), 0);
        assertEq(plainRevenue.balanceOf(address(nft1)), 0);
        assertEq(callbackRevenue.balanceOf(address(erc)), 2 * TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(address(erc)), 2 * TOKEN_AMOUNT);

        // The outer call overwrites the nested cursor with its own limit.
        // Collection remains live: the next one-item call visits the other NFT,
        // and the following call starts a fresh cycle.
        callbackRevenue.setMode(0);
        require(
            callbackRevenue.transfer(address(nft0), TOKEN_AMOUNT),
            "refund nft0"
        );
        require(
            plainRevenue.transfer(address(nft0), TOKEN_AMOUNT),
            "refund nft0 plain"
        );
        require(
            callbackRevenue.transfer(address(nft1), TOKEN_AMOUNT),
            "refund nft1"
        );
        require(
            plainRevenue.transfer(address(nft1), TOKEN_AMOUNT),
            "refund nft1 plain"
        );

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(callbackRevenue.balanceOf(address(nft0)), TOKEN_AMOUNT);
        assertEq(callbackRevenue.balanceOf(address(nft1)), 0);
        assertEq(callbackRevenue.balanceOf(address(erc)), 3 * TOKEN_AMOUNT);

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(callbackRevenue.balanceOf(address(nft0)), 0);
        assertEq(plainRevenue.balanceOf(address(nft0)), 0);
        assertEq(callbackRevenue.balanceOf(address(erc)), 4 * TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(address(erc)), 4 * TOKEN_AMOUNT);
    }

    function test_H1AsymmetryL09_ReentrantDistributePartialSnapshotPreservesPayouts()
        public
    {
        callbackRevenue.setMode(2); // MODE_DISTRIBUTE_ALL
        vm.roll(erc.LastDistribution() + PERIOD);

        // The callback starts and finishes an epoch after only nft0's
        // callback token has arrived. The plain token arrives later in the
        // outer call, and nft1 remains for a subsequent withdrawal.
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);

        assertEq(callbackRevenue.balanceOf(alice), 500);
        assertEq(callbackRevenue.balanceOf(bob), 500);
        assertEq(plainRevenue.balanceOf(alice), 0);
        assertEq(plainRevenue.balanceOf(bob), 0);
        assertEq(plainRevenue.balanceOf(address(erc)), TOKEN_AMOUNT);
        assertFalse(erc.LockedForDistribution());

        // Finish the collection the early epoch did not see, then run the
        // next epoch. The later balances include both remaining sources.
        callbackRevenue.setMode(0);
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(callbackRevenue.balanceOf(address(erc)), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(address(erc)), 2 * TOKEN_AMOUNT);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertFalse(erc.LockedForDistribution());

        // Across the two epochs each equal holder receives exactly half of
        // each token. The forced early snapshot changes timing, not payout.
        assertEq(callbackRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(callbackRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertEq(callbackRevenue.balanceOf(address(erc)), 0);
        assertEq(plainRevenue.balanceOf(address(erc)), 0);
    }

    function test_H1AsymmetryL09_ReentrantPartialDistributeCanBeCompleted() public {
        callbackRevenue.setMode(3); // MODE_DISTRIBUTE_ONE
        vm.roll(erc.LastDistribution() + PERIOD);

        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);

        // The callback leaves the epoch half-finished, but the outer call
        // still completes. Any caller can finish the remaining recipient.
        assertTrue(erc.LockedForDistribution());
        assertEq(callbackRevenue.balanceOf(alice), 500);
        assertEq(callbackRevenue.balanceOf(bob), 0);

        vm.prank(keeper);
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution());
        assertEq(callbackRevenue.balanceOf(bob), 500);

        // Collection was not permanently blocked by the callback's partial
        // epoch; after it completes, the remaining NFT can still be gathered.
        callbackRevenue.setMode(0);
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        assertEq(callbackRevenue.balanceOf(address(nft1)), 0);
        assertEq(plainRevenue.balanceOf(address(nft1)), 0);

        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.distribute(2);
        assertEq(callbackRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(callbackRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertFalse(erc.LockedForDistribution());
    }

    function test_H1AsymmetryL09_Control_NoCallbackPaysBothTokens() public {
        vm.roll(erc.LastDistribution() + PERIOD);
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(2);
        vm.prank(keeper);
        erc.distribute(2);

        assertEq(callbackRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(callbackRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(alice), TOKEN_AMOUNT);
        assertEq(plainRevenue.balanceOf(bob), TOKEN_AMOUNT);
        assertFalse(erc.LockedForDistribution());
    }
}