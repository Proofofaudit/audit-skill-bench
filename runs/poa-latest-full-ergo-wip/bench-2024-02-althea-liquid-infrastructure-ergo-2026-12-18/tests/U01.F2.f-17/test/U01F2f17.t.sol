// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

/// @notice U01.F2.f-17: a zero-count managed withdrawal emits the start of an
///         event stream without withdrawing from any managed NFT.
contract U01F2f17Test is Test {
    LiquidInfrastructureERC20 internal erc;
    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal keeper = makeAddr("keeper");

    bytes32 internal constant STARTED = keccak256("WithdrawalStarted()");
    bytes32 internal constant FINISHED = keccak256("WithdrawalFinished()");
    bytes32 internal constant WITHDRAWAL = keccak256("Withdrawal(address)");

    uint256 internal constant REVENUE = 500;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("managed-account");

        address[] memory tokens = new address[](1);
        tokens[0] = address(revenue);
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 0;
        nft.setThresholds(tokens, amounts);
        require(revenue.transfer(address(nft), REVENUE), "fund managed NFT");

        address[] memory managed = new address[](0);
        address[] memory approved = new address[](0);
        address[] memory distributable = new address[](1);
        distributable[0] = address(revenue);

        erc = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            managed,
            approved,
            5,
            distributable
        );

        nft.transferFrom(address(this), address(erc), nft.AccountId());
        erc.addManagedNFT(address(nft));
    }

    function _countTopic(Vm.Log[] memory logs, bytes32 topic)
        internal
        pure
        returns (uint256 count)
    {
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics.length > 0 && logs[i].topics[0] == topic) {
                count++;
            }
        }
    }

    function test_U01F2f17_ZeroCountWithdrawalEmitsStartWithoutCollection()
        public
    {
        assertEq(erc.ManagedNFTs(0), address(nft), "one managed NFT is live");
        assertEq(revenue.balanceOf(address(nft)), REVENUE);

        // Any caller can request a zero-length batch while nextWithdrawal is
        // zero. The call emits exactly one event: the start marker.
        vm.recordLogs();
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(0);
        Vm.Log[] memory firstLogs = vm.getRecordedLogs();

        assertEq(firstLogs.length, 1, "only WithdrawalStarted is emitted");
        assertEq(firstLogs[0].topics[0], STARTED);
        assertEq(firstLogs[0].emitter, address(erc));
        assertEq(_countTopic(firstLogs, FINISHED), 0, "no completion event");
        assertEq(_countTopic(firstLogs, WITHDRAWAL), 0, "no NFT withdrawal");

        // No balance moved and no state advanced.
        assertEq(revenue.balanceOf(address(nft)), REVENUE);
        assertEq(revenue.balanceOf(address(erc)), 0);

        // The cursor is still zero, so the same no-op call can manufacture a
        // second start-only stream without any intervening collection.
        vm.recordLogs();
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(0);
        Vm.Log[] memory secondLogs = vm.getRecordedLogs();

        assertEq(secondLogs.length, 1, "second no-op starts another stream");
        assertEq(secondLogs[0].topics[0], STARTED);
        assertEq(_countTopic(secondLogs, FINISHED), 0, "still no completion");
        assertEq(revenue.balanceOf(address(nft)), REVENUE);
    }

    function test_U01F2f17_Control_NonZeroWithdrawalCollectsAndFinishes()
        public
    {
        vm.recordLogs();
        vm.prank(keeper);
        erc.withdrawFromManagedNFTs(1);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        // A real one-item batch brackets the NFT withdrawal with both events.
        assertEq(_countTopic(logs, STARTED), 1, "one start event");
        assertEq(_countTopic(logs, WITHDRAWAL), 1, "one NFT withdrawal");
        assertEq(_countTopic(logs, FINISHED), 1, "one completion event");
        assertEq(logs[0].topics[0], STARTED, "collection starts first");
        assertEq(logs[logs.length - 1].topics[0], FINISHED, "completion last");

        assertEq(revenue.balanceOf(address(nft)), 0, "NFT is collected");
        assertEq(
            revenue.balanceOf(address(erc)),
            REVENUE,
            "real revenue reaches the ERC20"
        );
    }
}