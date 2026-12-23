// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";
import "contracts/AuditMocks.sol";

contract H1BoundaryL04Test is Test {
    LiquidInfrastructureNFT internal nft;
    NoReturnERC20 internal noReturn;
    TestERC20A internal standard;

    address internal operator = makeAddr("operator"); // approved NFT operator
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1h1boundaryl04");
        noReturn = new NoReturnERC20();
        standard = new TestERC20A();

        noReturn.transfer(address(nft), 500);
        standard.mint(address(nft), 500);
    }

    function _one(address token)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](1);
        tokens[0] = token;
    }

    function test_H1BoundaryL04_NoReturnTransferSucceedsWithEmptyReturndata()
        public
    {
        // The token itself is healthy: transfer executes and moves balances,
        // but a successful call returns no boolean data.
        (bool ok, bytes memory data) = address(noReturn).call(
            abi.encodeWithSelector(IERC20.transfer.selector, recipient, 1)
        );
        assertTrue(ok, "no-return transfer executes successfully");
        assertEq(data.length, 0, "successful transfer returns no bool");
        assertEq(
            noReturn.balanceOf(recipient),
            1,
            "balance moved despite empty returndata"
        );
    }

    function test_H1BoundaryL04_NoReturnTokenBalancePermanentlyLocked() public {
        address[] memory tokens = _one(address(noReturn));
        assertEq(noReturn.balanceOf(address(nft)), 500, "NFT starts with 500");
        uint256 ownerBefore = noReturn.balanceOf(address(this));

        // Owner withdrawal through withdrawBalances reverts in the typed
        // IERC20.transfer decode and leaves the balance in place.
        vm.expectRevert();
        nft.withdrawBalances(tokens);
        assertEq(
            noReturn.balanceOf(address(nft)),
            500,
            "owner path cannot move no-return token"
        );
        assertEq(
            noReturn.balanceOf(address(this)),
            ownerBefore,
            "owner receives nothing"
        );

        // The other withdrawal entry point fails for an approved operator too,
        // even with a caller-chosen destination.
        nft.approve(operator, 1);
        vm.prank(operator);
        vm.expectRevert();
        nft.withdrawBalancesTo(tokens, recipient);
        assertEq(
            noReturn.balanceOf(address(nft)),
            500,
            "approved operator cannot move no-return token"
        );
        assertEq(
            noReturn.balanceOf(recipient),
            0,
            "alternate destination receives nothing"
        );

        // Recovery only emits an event; it does not move an ERC20 balance.
        nft.recoverAccount();
        assertEq(
            noReturn.balanceOf(address(nft)),
            500,
            "recovery leaves the no-return balance locked"
        );

        // A standard token in the same NFT remains withdrawable, isolating the
        // lock to the no-return token while its 500 units stay behind.
        uint256 standardBefore = standard.balanceOf(address(this));
        nft.withdrawBalances(_one(address(standard)));
        assertEq(
            standard.balanceOf(address(this)),
            standardBefore + 500,
            "standard token still withdraws"
        );
        assertEq(
            noReturn.balanceOf(address(nft)),
            500,
            "no-return token remains permanently locked"
        );
    }

    function test_H1BoundaryL04_Control_StandardTokenWithdrawal() public {
        nft.withdrawBalancesTo(_one(address(standard)), recipient);

        assertEq(
            standard.balanceOf(recipient),
            500,
            "recipient gets full standard-token balance"
        );
        assertEq(
            standard.balanceOf(address(nft)),
            0,
            "standard token fully withdrawn"
        );
    }
}