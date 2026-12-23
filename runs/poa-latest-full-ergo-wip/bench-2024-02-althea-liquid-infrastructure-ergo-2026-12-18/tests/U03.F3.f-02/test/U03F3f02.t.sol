// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract U03F3F02Test is Test {
    event SuccessfulWithdrawal(address to, address[] erc20s, uint256[] amounts);

    LiquidInfrastructureNFT internal nft;
    TestERC20A internal revenue;

    address internal receiver = makeAddr("receiver");

    uint256 internal constant AMOUNT = 1_000_000;

    function setUp() public {
        revenue = new TestERC20A();
        nft = new LiquidInfrastructureNFT("althea1u03f3f02");
        revenue.mint(address(nft), AMOUNT);
    }

    function _tokens() internal view returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = address(revenue);
    }

    function _amounts(uint256 amount)
        internal
        pure
        returns (uint256[] memory amounts)
    {
        amounts = new uint256[](1);
        amounts[0] = amount;
    }

    function test_U03F3f02_SelfDestinationEmitsSuccessWithoutMovingTokens()
        public
    {
        address[] memory tokens = _tokens();
        uint256 ownerBalanceBefore = revenue.balanceOf(address(this));
        uint256 supplyBefore = revenue.totalSupply();

        vm.expectEmit(true, true, true, true);
        emit SuccessfulWithdrawal(
            address(nft),
            tokens,
            _amounts(AMOUNT)
        );
        nft.withdrawBalancesTo(tokens, address(nft));

        // The standard ERC20 self-transfer returns true, so the helper records
        // the full balance as withdrawn even though it never leaves the NFT.
        assertEq(
            revenue.balanceOf(address(nft)),
            AMOUNT,
            "the NFT still holds the entire balance after the reported withdrawal"
        );
        assertEq(
            revenue.balanceOf(address(this)),
            ownerBalanceBefore,
            "no revenue reached the Account owner"
        );
        assertEq(
            revenue.totalSupply(),
            supplyBefore,
            "the self-transfer neither burns nor creates supply"
        );
    }

    function test_U03F3f02_Control_ExternalDestinationReceivesBalance()
        public
    {
        address[] memory tokens = _tokens();

        vm.expectEmit(true, true, true, true);
        emit SuccessfulWithdrawal(
            receiver,
            tokens,
            _amounts(AMOUNT)
        );
        nft.withdrawBalancesTo(tokens, receiver);

        assertEq(
            revenue.balanceOf(receiver),
            AMOUNT,
            "a valid external destination receives the full balance"
        );
        assertEq(
            revenue.balanceOf(address(nft)),
            0,
            "the NFT balance is cleared only for a real delivery"
        );
    }
}