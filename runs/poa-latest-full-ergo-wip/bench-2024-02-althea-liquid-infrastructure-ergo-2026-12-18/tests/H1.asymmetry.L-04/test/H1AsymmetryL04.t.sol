// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract H1AsymmetryL04Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice"); // early holder
    address internal bob = makeAddr("bob"); // later holder with the same balance
    address internal keeper = makeAddr("keeper");

    uint256 internal constant PERIOD = 5;

    function setUp() public {
        revenue = new TestERC20A();

        address[] memory managed = new address[](0);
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

        erc.mint(alice, 100);
        erc.mint(bob, 100);
        require(revenue.transfer(address(erc), 200), "fund epoch");
        vm.roll(erc.LastDistribution() + PERIOD);
    }

    function _tokenList(address token, uint256 count)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            tokens[i] = token;
        }
    }

    function test_H1AsymmetryL04_DuplicateTokenEntriesOverpayEarlyHolderAndStrandLaterHolder()
        public
    {
        // The owner applies a configuration the setter accepts: the same
        // revenue token twice. No malicious intent is needed.
        erc.setDistributableERC20s(_tokenList(address(revenue), 2));

        // _beginDistribution snapshots the same 200-unit balance once per
        // entry: entitlement 1 per share for index 0 and again for index 1.
        vm.prank(keeper);
        erc.distribute(1);
        assertEq(
            revenue.balanceOf(alice),
            200,
            "alice is paid twice for one 100-share balance"
        );
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "the duplicate entries drain the single real balance"
        );

        // Bob's equal 100-share balance is paid from tokens Alice already
        // took. The standard ERC20 transfer reverts, so the cursor cannot
        // reach the end of the epoch.
        vm.prank(keeper);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "later payout reverts once duplicates exhaust the balance");
        assertTrue(erc.LockedForDistribution(), "epoch is stuck on bob");
        assertEq(
            revenue.balanceOf(bob),
            0,
            "bob loses his entire 100-unit epoch share"
        );
    }

    function test_H1AsymmetryL04_Control_UniqueTokenEntryPaysEachHolderOnce()
        public
    {
        erc.setDistributableERC20s(_tokenList(address(revenue), 1));

        vm.prank(keeper);
        erc.distribute(1);
        vm.prank(keeper);
        erc.distribute(1);

        assertEq(revenue.balanceOf(alice), 100, "alice is paid once");
        assertEq(revenue.balanceOf(bob), 100, "bob keeps his epoch share");
        assertEq(
            revenue.balanceOf(address(erc)),
            0,
            "the epoch pays exactly the snapshotted balance"
        );
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");
    }
}