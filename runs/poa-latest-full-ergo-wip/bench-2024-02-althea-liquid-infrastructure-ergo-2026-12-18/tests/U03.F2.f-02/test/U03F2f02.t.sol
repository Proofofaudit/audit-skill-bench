// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract FeeOnTransferRevenueToken {
    mapping(address => uint256) public balanceOf;
    address public immutable feeSink;

    constructor(address _feeSink) {
        feeSink = _feeSink;
    }

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount)
        external
        returns (bool)
    {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        uint256 fee = amount / 100;
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount - fee;
        balanceOf[feeSink] += fee;
        return true;
    }
}

contract StandardRevenueToken {
    mapping(address => uint256) public balanceOf;

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount)
        external
        returns (bool)
    {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U03F2F02Test is Test {
    LiquidInfrastructureNFT internal nft;
    address internal feeSink = makeAddr("feeSink");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f2f02");
    }

    function _one(address token)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](1);
        tokens[0] = token;
    }

    function _recordedWithdrawal()
        internal
        returns (
            address to,
            address[] memory erc20s,
            uint256[] memory amounts
        )
    {
        Vm.Log[] memory entries = vm.getRecordedLogs();
        bytes32 topic = keccak256(
            "SuccessfulWithdrawal(address,address[],uint256[])"
        );
        bool found;
        for (uint256 i = 0; i < entries.length; i++) {
            if (
                entries[i].emitter == address(nft) &&
                entries[i].topics.length > 0 &&
                entries[i].topics[0] == topic
            ) {
                (to, erc20s, amounts) = abi.decode(
                    entries[i].data,
                    (address, address[], uint256[])
                );
                found = true;
            }
        }
        assertTrue(found, "SuccessfulWithdrawal event missing");
    }

    function test_U03F2f02_FeeOnTransferEventOverstatesDelivery() public {
        FeeOnTransferRevenueToken token = new FeeOnTransferRevenueToken(
            feeSink
        );
        token.seed(address(nft), 10_000);
        address[] memory tokens = _one(address(token));

        vm.recordLogs();
        nft.withdrawBalancesTo(tokens, recipient);

        uint256 delivered = token.balanceOf(recipient);
        assertEq(delivered, 9_900, "recipient receives net of the token fee");
        assertEq(token.balanceOf(feeSink), 100, "token keeps its fee");
        assertEq(token.balanceOf(address(nft)), 0, "NFT transfers its full balance");

        (address to, address[] memory loggedTokens, uint256[] memory amounts) =
            _recordedWithdrawal();
        assertEq(to, recipient, "event destination");
        assertEq(loggedTokens.length, 1, "one token logged");
        assertEq(loggedTokens[0], address(token), "event token");
        assertEq(amounts.length, 1, "one amount logged");
        assertEq(amounts[0], 10_000, "event records the pre-transfer balance");
        assertGt(amounts[0], delivered, "event exceeds delivered revenue");
    }

    function test_U03F2f02_Control_StandardTokenEventMatchesDelivery() public {
        StandardRevenueToken token = new StandardRevenueToken();
        token.seed(address(nft), 10_000);
        address[] memory tokens = _one(address(token));

        vm.recordLogs();
        nft.withdrawBalancesTo(tokens, recipient);

        uint256 delivered = token.balanceOf(recipient);
        assertEq(delivered, 10_000, "recipient receives full withdrawal");
        assertEq(token.balanceOf(address(nft)), 0, "NFT emptied");

        (address to, address[] memory loggedTokens, uint256[] memory amounts) =
            _recordedWithdrawal();
        assertEq(to, recipient, "event destination");
        assertEq(loggedTokens.length, 1, "one token logged");
        assertEq(loggedTokens[0], address(token), "event token");
        assertEq(amounts.length, 1, "one amount logged");
        assertEq(amounts[0], delivered, "event matches delivered revenue");
    }
}