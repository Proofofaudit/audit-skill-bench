// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

contract U01F3f07Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A[] internal tokens;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant PERIOD = 5;
    uint256 internal constant BLOCK_GAS_LIMIT = 30_000_000;
    uint256 internal constant LARGE_TOKEN_COUNT = 600;

    function _setupDistribution(uint256 tokenCount) internal {
        address[] memory approved = new address[](2);
        approved[0] = alice;
        approved[1] = bob;
        address[] memory managed = new address[](0);
        address[] memory distributable = new address[](tokenCount);

        for (uint256 i = 0; i < tokenCount; i++) {
            TestERC20A token = new TestERC20A();
            tokens.push(token);
            distributable[i] = address(token);
        }

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            PERIOD,
            distributable
        );

        for (uint256 i = 0; i < tokenCount; i++) {
            tokens[i].transfer(address(erc), 200);
        }

        erc.mint(alice, 100);
        erc.mint(bob, 100);
    }

    function test_U01F3f07_OneHolderPayoutExceedsBlockGasWithLegitimateTokenList() public {
        _setupDistribution(LARGE_TOKEN_COUNT);

        // Measure the same epoch without any approved recipient. This runs
        // _beginDistribution and _endDistribution over all 600 token entries,
        // but skips the per-holder transfer loop.
        erc.disapproveHolder(alice);
        erc.disapproveHolder(bob);
        vm.roll(erc.LastDistribution() + PERIOD);

        uint256 gasBefore = gasleft();
        (bool beginOnlyOk, ) = address(erc).call(
            abi.encodeWithSignature("distribute(uint256)", 2)
        );
        uint256 beginOnlyGas = gasBefore - gasleft();
        assertTrue(beginOnlyOk, "begin/end-only epoch fits in a block");
        assertLt(beginOnlyGas, BLOCK_GAS_LIMIT, "begin/end-only epoch gas");
        emit log_named_uint("begin/end-only gas", beginOnlyGas);

        // Re-approve both holders and start the next epoch. Alice is still the
        // first holder, so distribute(1) now pays exactly one holder across the
        // same 600 legitimate token contracts with a 30m-gas call.
        erc.approveHolder(alice);
        erc.approveHolder(bob);
        vm.roll(erc.LastDistribution() + PERIOD);

        gasBefore = gasleft();
        (bool payoutOk, bytes memory payoutData) = address(erc).call{
            gas: BLOCK_GAS_LIMIT
        }(abi.encodeWithSignature("distribute(uint256)", 1));
        uint256 payoutGas = gasBefore - gasleft();
        emit log_named_bytes("payout returndata", payoutData);
        assertFalse(payoutOk, "one-holder payout must fail at the block gas limit");
        assertGt(payoutGas, 29_999_000, "the 30m-gas payout call exhausted its gas");
        emit log_named_uint("one-holder payout gas", payoutGas);

        // The failed first batch rolls back the epoch. No holder is paid and
        // mint/burn remain blocked by the overdue mandatory distribution.
        assertFalse(erc.LockedForDistribution(), "failed epoch start rolled back");
        assertEq(tokens[0].balanceOf(alice), 0, "Alice received no revenue");
        assertEq(tokens[0].balanceOf(bob), 0, "Bob received no revenue");
        assertEq(tokens[0].balanceOf(address(erc)), 200, "revenue remains in the ERC20");
        vm.expectRevert("must distribute before minting or burning");
        erc.mint(alice, 1);
        vm.prank(alice);
        vm.expectRevert("must distribute before minting or burning");
        erc.burn(1);

        // The owner can recover liveness only by shortening the list. This is
        // the trusted-role workaround, not a holder-level batching mechanism.
        address[] memory shortened = new address[](1);
        shortened[0] = address(tokens[0]);
        erc.setDistributableERC20s(shortened);
        erc.distribute(2);
        assertEq(tokens[0].balanceOf(alice), 100, "short list pays Alice");
        assertEq(tokens[0].balanceOf(bob), 100, "short list pays Bob");
        assertEq(tokens[0].balanceOf(address(erc)), 0, "short list pays token zero");
    }

    function test_U01F3f07_Control_SmallTokenListPaysEachHolder() public {
        _setupDistribution(2);
        vm.roll(erc.LastDistribution() + PERIOD);

        erc.distribute(1);
        assertEq(tokens[0].balanceOf(alice), 100, "Alice paid token zero");
        assertEq(tokens[1].balanceOf(alice), 100, "Alice paid token one");
        assertEq(tokens[0].balanceOf(bob), 0, "Bob not paid before his batch");
        assertTrue(erc.LockedForDistribution(), "second holder remains");

        erc.distribute(1);
        assertEq(tokens[0].balanceOf(bob), 100, "Bob paid token zero");
        assertEq(tokens[1].balanceOf(bob), 100, "Bob paid token one");
        assertFalse(erc.LockedForDistribution(), "small-list epoch finalized");
        assertEq(tokens[0].balanceOf(address(erc)), 0, "token zero fully paid");
        assertEq(tokens[1].balanceOf(address(erc)), 0, "token one fully paid");
    }
}
