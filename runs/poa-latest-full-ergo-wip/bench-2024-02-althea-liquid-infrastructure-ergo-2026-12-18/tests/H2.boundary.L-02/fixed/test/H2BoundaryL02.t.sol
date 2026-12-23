// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice An ERC20 that successfully transfers the requested amount out of
/// the sender's balance but charges a fee before crediting the recipient.
/// The transfer returns true even when the recipient receives less.
contract FeeOnTransferERC20 is TestERC20A {
    address public immutable feeSink;
    uint256 public feeBps;

    constructor(address sink) {
        feeSink = sink;
    }

    function setFeeBps(uint256 bps) external {
        feeBps = bps;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        uint256 fee = (amount * feeBps) / 10_000;
        if (fee > 0) {
            require(super.transfer(feeSink, fee), "fee leg failed");
        }
        return super.transfer(to, amount - fee);
    }
}

contract H2BoundaryL02Test is Test {
    LiquidInfrastructureERC20 internal erc;
    FeeOnTransferERC20 internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal feeSink = makeAddr("feeSink");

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
        revenue = new FeeOnTransferERC20(feeSink);
        _deploy(address(revenue));
    }

    function _fundEpoch() internal {
        revenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _assertBookedInFull(
        Vm.Log[] memory logs,
        address recipient,
        uint256 expected
    ) internal {
        for (uint256 i = 0; i < logs.length; i++) {
            if (
                logs[i].emitter == address(erc) &&
                logs[i].topics.length > 0 &&
                logs[i].topics[0] ==
                keccak256("Distribution(address,address[],uint256[])")
            ) {
                (address eventRecipient, , uint256[] memory amounts) = abi.decode(
                    logs[i].data,
                    (address, address[], uint256[])
                );
                if (eventRecipient == recipient) {
                    assertEq(amounts[0], expected, "event books entitlement, not delivery");
                    return;
                }
            }
        }
        revert("Distribution event not found");
    }

    function test_H2BoundaryL02_ShortDeliveryBookedInFullAndClaimErased() public {
        _fundEpoch();
        revenue.setFeeBps(1_000);

        vm.recordLogs();
        erc.distribute(2);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        // Each holder is entitled to 100 but the token's 10% fee credits 90.
        assertEq(revenue.balanceOf(alice), 90, "alice receives less than entitlement");
        assertEq(revenue.balanceOf(bob), 90, "bob receives less than entitlement");
        assertEq(revenue.balanceOf(feeSink), 20, "fee leaves the protocol");
        assertEq(revenue.balanceOf(address(erc)), 0, "no shortfall remains to redistribute");

        // The payout path saw true and recorded the full 100 for each holder.
        _assertBookedInFull(logs, alice, 100);
        _assertBookedInFull(logs, bob, 100);

        // The epoch finalizes and erases the entitlement snapshot.
        assertFalse(erc.LockedForDistribution(), "epoch finalizes despite short delivery");
        assertEq(erc.LastDistribution(), block.number, "epoch counts as completed");

        // With the fee left in place, there is no remaining protocol balance and
        // no state from which either holder can recover the 10-unit shortfall.
        vm.roll(erc.LastDistribution() + PERIOD);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 90, "alice cannot recover shortfall");
        assertEq(revenue.balanceOf(bob), 90, "bob cannot recover shortfall");
        assertEq(revenue.balanceOf(feeSink), 20, "shortfall remains outside protocol");
    }

    function test_H2BoundaryL02_FullFeeReceivesZeroWhileRecordedPaid() public {
        _fundEpoch();
        revenue.setFeeBps(10_000);

        vm.recordLogs();
        erc.distribute(2);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertEq(revenue.balanceOf(alice), 0, "alice receives zero");
        assertEq(revenue.balanceOf(bob), 0, "bob receives zero");
        assertEq(revenue.balanceOf(feeSink), 200, "entire epoch diverted to fee");
        _assertBookedInFull(logs, alice, 100);
        _assertBookedInFull(logs, bob, 100);
        assertFalse(erc.LockedForDistribution(), "zero delivery still finalizes epoch");
    }

    function test_H2BoundaryL02_Control_FullDeliveryPaysAndFinalizes() public {
        TestERC20A normalRevenue = new TestERC20A();
        _deploy(address(normalRevenue));
        normalRevenue.transfer(address(erc), 200);
        vm.roll(erc.LastDistribution() + PERIOD);

        vm.recordLogs();
        erc.distribute(2);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertEq(normalRevenue.balanceOf(alice), 100, "alice paid in full");
        assertEq(normalRevenue.balanceOf(bob), 100, "bob paid in full");
        assertEq(normalRevenue.balanceOf(address(erc)), 0, "epoch fully paid");
        _assertBookedInFull(logs, alice, 100);
        _assertBookedInFull(logs, bob, 100);
        assertFalse(erc.LockedForDistribution(), "normal epoch finalizes");
    }
}
