// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice A revenue token that reports a failed transfer by returning false
/// instead of reverting. This is valid ERC20 behavior and the branch
/// `if (toDistribute.transfer(...))` in distribute is written to accept it.
contract FalseReturningERC20 is TestERC20A {
    mapping(address => bool) public refuseRecipient;
    bool public refuseAll;

    function setRefuseRecipient(address recipient, bool refuse) public {
        refuseRecipient[recipient] = refuse;
    }

    function setRefuseAll(bool refuse) public {
        refuseAll = refuse;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        if (refuseAll || refuseRecipient[to]) {
            return false;
        }
        return super.transfer(to, amount);
    }
}

contract H1BoundaryL01Test is Test {
    LiquidInfrastructureERC20 internal erc;
    FalseReturningERC20 internal revenue;

    address internal alice = makeAddr("alice"); // honest holder, paid first
    address internal bob = makeAddr("bob"); // holder whose payout returns false

    uint256 internal constant PERIOD = 5;

    function _deploy(address revenueToken) internal {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory distributable = new address[](1);
        distributable[0] = revenueToken;

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function setUp() public {
        revenue = new FalseReturningERC20();
        _deploy(address(revenue));
    }

    function _fundEpoch() internal {
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function test_H1BoundaryL01_FalseTransferErasesUnpaidHolderClaim() public {
        _fundEpoch();

        // The revenue token refuses bob's payout by returning false, not reverting.
        revenue.setRefuseRecipient(bob, true);

        vm.recordLogs();
        erc.distribute(2);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        // Alice's payout went through; bob's false result was recorded as a zero receipt.
        assertEq(revenue.balanceOf(alice), 100, "alice is paid her epoch share");
        assertEq(revenue.balanceOf(bob), 0, "bob receives nothing");

        // The epoch nevertheless finalized: the cursor passed bob and the
        // entitlement snapshot that was the only record of his claim is gone.
        assertFalse(erc.LockedForDistribution(), "epoch finalized with bob unpaid");
        assertEq(erc.LastDistribution(), block.number, "epoch counted as completed");

        // The Distribution event for bob shows a zero receipt, not a payment.
        bool sawBobZeroReceipt;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].emitter == address(erc) && logs[i].topics.length > 0 &&
                logs[i].topics[0] == keccak256("Distribution(address,address[],uint256[])")) {
                (address recipient, address[] memory tokens, uint256[] memory amounts) =
                    abi.decode(logs[i].data, (address, address[], uint256[]));
                if (recipient == bob) {
                    assertEq(tokens[0], address(revenue), "bob event names revenue token");
                    assertEq(amounts[0], 0, "bob event records zero receipt");
                    sawBobZeroReceipt = true;
                }
            }
        }
        assertTrue(sawBobZeroReceipt, "bob's Distribution event was emitted");

        // No state remains from which bob could claim the 100 units he was owed:
        // the next epoch recomputes entitlement from the remaining balance and
        // the unpaid 100 sits in the contract outside any entitlement snapshot.
        revenue.setRefuseRecipient(bob, false);
        vm.roll(erc.LastDistribution() + PERIOD);
        erc.distribute(2);
        assertEq(revenue.balanceOf(bob), 0, "bob cannot recover the erased epoch share");
        assertEq(revenue.balanceOf(address(erc)), 100, "unpaid share stays trapped");
    }

    function test_H1BoundaryL01_TokenWideFalseCompletesEpochWithAllHoldersUnpaid() public {
        _fundEpoch();
        revenue.setRefuseAll(true);

        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 0, "alice unpaid");
        assertEq(revenue.balanceOf(bob), 0, "bob unpaid");
        assertFalse(erc.LockedForDistribution(), "epoch completes with nobody paid");
        assertEq(revenue.balanceOf(address(erc)), 200, "entire epoch remains in contract");
    }

    function test_H1BoundaryL01_Control_SuccessfulTransferPaysHolder() public {
        TestERC20A normalRevenue = new TestERC20A();
        _deploy(address(normalRevenue));
        normalRevenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(2);

        assertEq(normalRevenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(normalRevenue.balanceOf(bob), 100, "bob paid in full");
        assertFalse(erc.LockedForDistribution(), "epoch finalized after full payout");
        assertEq(normalRevenue.balanceOf(address(erc)), 0, "no unpaid balance remains");
    }
}