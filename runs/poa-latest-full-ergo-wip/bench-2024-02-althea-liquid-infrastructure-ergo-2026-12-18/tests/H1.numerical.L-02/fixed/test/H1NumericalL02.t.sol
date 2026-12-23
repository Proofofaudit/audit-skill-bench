// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice Revenue token that returns false instead of reverting when the
/// payer has insufficient balance, as permitted by ERC20.
contract FalseReturnRevenue is ERC20 {
    constructor() ERC20("False Return Revenue", "FRR") {
        _mint(msg.sender, 1000000 ether);
    }

    function transfer(address to, uint256 amount)
        public
        override
        returns (bool)
    {
        if (balanceOf(msg.sender) < amount) {
            return false;
        }
        _transfer(msg.sender, to, amount);
        return true;
    }
}

contract H1NumericalL02Test is Test {
    address internal alice = makeAddr("alice"); // funded attacker account
    address internal bob = makeAddr("bob"); // zero-balance attacker account
    address internal carol = makeAddr("carol"); // honest later holder

    uint256 internal constant PERIOD = 5;

    function _deploy(address revenue) internal returns (LiquidInfrastructureERC20 erc) {
        address[] memory managed = new address[](0);
        address[] memory approved = new address[](3);
        approved[0] = alice;
        approved[1] = bob;
        approved[2] = carol;
        address[] memory distributable = new address[](1);
        distributable[0] = revenue;
        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );
    }

    function _duplicateBob() internal {
        // Ten zero-value receipts each append bob while his balance stays 0.
        vm.startPrank(alice);
        for (uint256 i = 0; i < 10; i++) {
            erc.transfer(bob, 0);
        }
        // The funded receipt appends an eleventh entry; alice is removed.
        erc.transfer(bob, 100);
        vm.stopPrank();
    }

    LiquidInfrastructureERC20 internal erc;

    function test_H1NumericalL02_ZeroValueTransfersDuplicateEntriesAndOverdrawEpoch() public {
        FalseReturnRevenue revenue = new FalseReturnRevenue();
        erc = _deploy(address(revenue));
        erc.mint(alice, 100);

        _duplicateBob();
        erc.mint(carol, 900);
        revenue.transfer(address(erc), 1000);
        vm.roll(erc.LastDistribution() + PERIOD);

        // Holders are eleven bob entries followed by carol. Entitlement is
        // 1000 / 1000 = 1 per share, so each bob entry claims 100 and carol
        // claims 900 against a 1,000-unit balance.
        erc.distribute(12);

        // Ten bob entries drain the epoch; the eleventh pays false/zero.
        assertEq(revenue.balanceOf(bob), 1000, "duplicate entries overdraw the epoch");
        // Carol's equal-supply share is unpaid even though the epoch ends.
        assertEq(revenue.balanceOf(carol), 0, "later holder loses her whole share");
        assertFalse(erc.LockedForDistribution(), "false returns let the epoch finish");
    }

    function test_H1NumericalL02_RevertingRevenueTokenStrandsLaterHolder() public {
        TestERC20A revenue = new TestERC20A();
        erc = _deploy(address(revenue));
        erc.mint(alice, 100);

        _duplicateBob();
        erc.mint(carol, 900);
        revenue.transfer(address(erc), 1000);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(10);
        assertEq(revenue.balanceOf(bob), 1000, "ten duplicate entries drain the epoch");

        // The eleventh bob entry has the same 100-unit entitlement with no
        // balance left, so a reverting ERC20 reverts the batch and the cursor.
        vm.expectRevert();
        erc.distribute(1);

        assertTrue(erc.LockedForDistribution(), "epoch remains locked");
        assertEq(revenue.balanceOf(carol), 0, "carol is never reached");
    }

    function test_H1NumericalL02_Control_SingleEntryPaidOnce() public {
        TestERC20A revenue = new TestERC20A();
        erc = _deploy(address(revenue));
        erc.mint(alice, 100);

        vm.prank(alice);
        erc.transfer(bob, 100);
        erc.mint(carol, 900);
        revenue.transfer(address(erc), 1000);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(2);

        assertEq(revenue.balanceOf(bob), 100, "one bob entry is paid once");
        assertEq(revenue.balanceOf(carol), 900, "carol keeps her share");
        assertFalse(erc.LockedForDistribution(), "epoch completes normally");
    }
}