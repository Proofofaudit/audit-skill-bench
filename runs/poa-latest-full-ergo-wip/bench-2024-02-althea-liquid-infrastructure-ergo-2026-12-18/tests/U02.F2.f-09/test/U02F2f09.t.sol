// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/TestERC20A.sol";

/// @notice U02.F2.f-09: setDistributableERC20s accepts addresses with no
///         contract code. _beginDistribution then calls balanceOf on the
///         entry; the ABI decode of the empty returndata reverts, so the
///         epoch cannot start and the mint/burn timing rule stays unmet.
contract U02F2f09Test is Test {
    LiquidInfrastructureERC20 internal erc;
    TestERC20A internal revenue;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal keeper = makeAddr("keeper");
    address internal eoa = makeAddr("eoa");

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

    function _setSoleDistributable(address token) internal {
        address[] memory tokens = new address[](1);
        tokens[0] = token;
        erc.setDistributableERC20s(tokens);
    }

    function test_U02F2f09_ZeroAddressEntryBlocksDistributionAndSupply() public {
        // The setter stores address(0) without validation.
        _setSoleDistributable(address(0));

        // _beginDistribution calls IERC20(0).balanceOf(this). The call
        // succeeds with empty returndata and the uint256 decode reverts,
        // rolling back LockedForDistribution.
        // At the EVM level the call to a codeless account succeeds with empty
        // returndata. The high-level balanceOf call cannot decode a uint256
        // from it, so _beginDistribution reverts.
        (bool rawOk, bytes memory raw) = address(0).staticcall(
            abi.encodeWithSignature("balanceOf(address)", address(erc))
        );
        assertTrue(rawOk, "low-level call to a codeless account succeeds");
        assertEq(raw.length, 0, "codeless account returns no uint256");

        vm.prank(keeper);
        (bool ok, ) = address(erc).call(
            abi.encodeWithSelector(erc.distribute.selector, 1)
        );
        assertFalse(ok, "distribution reverts on the codeless balanceOf");
        assertFalse(
            erc.LockedForDistribution(),
            "the reverted start never commits the lock"
        );

        // The epoch never advances, so mint and burn stay blocked by
        // _isPastMinDistributionPeriod.
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mint(alice, 1);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        // The revenue is stranded in the contract and no holder is paid.
        assertEq(revenue.balanceOf(address(erc)), 200, "revenue escrowed");
        assertEq(revenue.balanceOf(alice), 0, "alice unpaid");
        assertEq(revenue.balanceOf(bob), 0, "bob unpaid");
    }

    function test_U02F2f09_EOAEntryBlocksDistribution() public {
        // An account with no code behaves the same as the zero address.
        assertEq(eoa.code.length, 0, "EOA has no code");
        _setSoleDistributable(eoa);

        vm.prank(keeper);
        vm.expectRevert();
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "epoch never starts");
        assertEq(revenue.balanceOf(address(erc)), 200, "revenue escrowed");
    }

    function test_U02F2f09_RenouncedOwnershipMakesBlockPermanent() public {
        _setSoleDistributable(address(0));
        erc.renounceOwnership();

        // Nobody can replace the invalid list, so every start attempt
        // reverts at the same decode forever.
        vm.expectRevert();
        _setSoleDistributable(address(revenue));

        vm.prank(keeper);
        vm.expectRevert();
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "epoch never starts");

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);
        assertEq(revenue.balanceOf(address(erc)), 200, "revenue locked");
    }

    function test_U02F2f09_Control_ValidTokenDistributesAndUnlocksSupply() public {
        vm.prank(keeper);
        erc.distribute(2);

        assertEq(revenue.balanceOf(alice), 100, "alice paid once");
        assertEq(revenue.balanceOf(bob), 100, "bob paid once");
        assertEq(revenue.balanceOf(address(erc)), 0, "only real balance paid");
        assertFalse(erc.LockedForDistribution(), "normal epoch completes");

        // The completed epoch refreshes LastDistribution, so the owner can
        // mint again immediately.
        erc.mint(alice, 1);
        assertEq(erc.balanceOf(alice), 101, "mint works after distribution");
    }
}