// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract SimpleRevenueToken {
    mapping(address => uint256) public balanceOf;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract RevertingRevenueToken {
    mapping(address => uint256) public balanceOf;
    bool public transfersBlocked;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function setTransfersBlocked(bool value) external {
        transfersBlocked = value;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(!transfersBlocked, "token transfer blocked");
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U03F1F02Test is Test {
    LiquidInfrastructureNFT internal nft;
    RevertingRevenueToken internal reverting;
    SimpleRevenueToken internal healthy;

    address internal operator = makeAddr("operator");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f1f02");
        reverting = new RevertingRevenueToken();
        healthy = new SimpleRevenueToken();

        reverting.mint(address(nft), 100);
        healthy.mint(address(nft), 200);
    }

    function _tokens(
        address first,
        address second
    ) internal pure returns (address[] memory tokens) {
        tokens = new address[](2);
        tokens[0] = first;
        tokens[1] = second;
    }

    function test_U03F1f02_RevertingTokenBlocksWholeWithdrawal() public {
        reverting.setTransfersBlocked(true);

        // The healthy token transfers first, then the reverting token aborts
        // the loop; the whole transaction rolls the healthy transfer back.
        vm.expectRevert(bytes("token transfer blocked"));
        nft.withdrawBalances(
            _tokens(address(healthy), address(reverting))
        );
        assertEq(
            healthy.balanceOf(address(nft)),
            200,
            "healthy transfer before the failing token is rolled back"
        );
        assertEq(
            reverting.balanceOf(address(nft)),
            100,
            "reverting token balance stays in the NFT"
        );
        assertEq(
            healthy.balanceOf(address(this)),
            0,
            "owner receives no healthy tokens from the reverted batch"
        );

        // Reversing the order does not help: the healthy token after the
        // failing entry is never reached.
        vm.expectRevert(bytes("token transfer blocked"));
        nft.withdrawBalances(
            _tokens(address(reverting), address(healthy))
        );
        assertEq(
            healthy.balanceOf(address(nft)),
            200,
            "healthy token after the failing entry is unreachable"
        );
        assertEq(
            healthy.balanceOf(address(this)),
            0,
            "owner still receives nothing"
        );

        // The approved-operator path fails the same way and sends nothing to
        // its chosen destination.
        nft.approve(operator, nft.AccountId());
        vm.prank(operator);
        vm.expectRevert(bytes("token transfer blocked"));
        nft.withdrawBalancesTo(
            _tokens(address(reverting), address(healthy)),
            recipient
        );
        assertEq(
            healthy.balanceOf(recipient),
            0,
            "operator destination receives no healthy tokens"
        );
    }

    function test_U03F1f02_ManagedERC20CollectionCannotSkipRevertingThreshold()
        public
    {
        address[] memory noManaged = new address[](0);
        address[] memory approvedHolders = new address[](1);
        approvedHolders[0] = address(this);
        address[] memory distributable = new address[](2);
        distributable[0] = address(reverting);
        distributable[1] = address(healthy);

        LiquidInfrastructureERC20 erc20 = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            noManaged,
            approvedHolders,
            1,
            distributable
        );

        address[] memory thresholds = _tokens(
            address(healthy),
            address(reverting)
        );
        uint256[] memory amounts = new uint256[](2);
        nft.setThresholds(thresholds, amounts);
        nft.transferFrom(address(this), address(erc20), nft.AccountId());
        erc20.addManagedNFT(address(nft));

        reverting.setTransfersBlocked(true);

        // withdrawFromManagedNFTs passes getThresholds() directly, so the
        // manager cannot exclude the reverting entry. The healthy transfer
        // that runs first is rolled back with the rest of the collection.
        vm.expectRevert(bytes("token transfer blocked"));
        erc20.withdrawFromAllManagedNFTs();
        assertEq(
            healthy.balanceOf(address(erc20)),
            0,
            "managed ERC20 collects no healthy revenue"
        );
        assertEq(
            reverting.balanceOf(address(erc20)),
            0,
            "managed ERC20 collects no reverting-token revenue"
        );
        assertEq(
            healthy.balanceOf(address(nft)),
            200,
            "healthy balance remains trapped in the managed NFT"
        );
        assertEq(
            reverting.balanceOf(address(nft)),
            100,
            "reverting balance remains in the managed NFT"
        );

        // The same full threshold list collects once the token stops
        // reverting: the token's transfer behavior is the only blocker.
        reverting.setTransfersBlocked(false);
        erc20.withdrawFromAllManagedNFTs();
        assertEq(
            healthy.balanceOf(address(erc20)),
            200,
            "healthy revenue collected after unblocking"
        );
        assertEq(
            reverting.balanceOf(address(erc20)),
            100,
            "reverting-token revenue collected after unblocking"
        );
    }

    function test_U03F1f02_Control_BatchSucceedsWithoutRevertingToken()
        public
    {
        SimpleRevenueToken second = new SimpleRevenueToken();
        second.mint(address(nft), 50);

        nft.withdrawBalances(_tokens(address(healthy), address(second)));

        assertEq(healthy.balanceOf(address(this)), 200, "first token paid");
        assertEq(second.balanceOf(address(this)), 50, "second token paid");
        assertEq(healthy.balanceOf(address(nft)), 0, "NFT emptied");
    }

    function test_U03F1f02_Control_SameListSucceedsWhenTokenUnblocked()
        public
    {
        nft.withdrawBalances(
            _tokens(address(reverting), address(healthy))
        );

        assertEq(reverting.balanceOf(address(this)), 100, "first token paid");
        assertEq(healthy.balanceOf(address(this)), 200, "second token paid");
        assertEq(reverting.balanceOf(address(nft)), 0, "reverting token emptied");
        assertEq(healthy.balanceOf(address(nft)), 0, "healthy token emptied");
    }
}