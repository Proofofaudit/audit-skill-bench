// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract RevenueToken {
    mapping(address => uint256) public balanceOf;
    uint256 public totalSupply;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(to != address(0), "transfer to zero");
        if (balanceOf[msg.sender] < amount) {
            return false;
        }
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract U02F2Test is Test {
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
    address internal dummy = makeAddr("dummy");
    address internal attacker = makeAddr("attacker");

    RevenueToken internal revenue;
    RevenueToken internal otherRevenue;

    function setUp() public {
        revenue = new RevenueToken();
        otherRevenue = new RevenueToken();
    }

    function _deploy(
        uint256 minPeriod,
        address[] memory approved,
        address[] memory distributable
    ) internal returns (LiquidInfrastructureERC20) {
        address[] memory managed = new address[](0);
        return
            new LiquidInfrastructureERC20(
                "Liquid Infrastructure",
                "LIQ",
                managed,
                approved,
                minPeriod,
                distributable
            );
    }

    function _approved(address a, address b, address c) internal pure returns (address[] memory approved) {
        approved = new address[](3);
        approved[0] = a;
        approved[1] = b;
        approved[2] = c;
    }

    function _oneToken(address token) internal pure returns (address[] memory distributable) {
        distributable = new address[](1);
        distributable[0] = token;
    }

    function _fund(RevenueToken token, address to, uint256 amount) internal {
        token.mint(address(this), amount);
        token.transfer(to, amount);
    }

    function _makeDue(LiquidInfrastructureERC20 erc, uint256 period) internal {
        vm.roll(erc.LastDistribution() + period);
    }

    function test_PermissionlessZeroAmountTransferFromDuplicatesHolder() public {
        LiquidInfrastructureERC20 erc = _deploy(5, _approved(alice, bob, carol), _oneToken(address(revenue)));
        erc.mint(bob, 100);

        vm.prank(attacker);
        erc.transferFrom(dummy, alice, 0);
        vm.prank(attacker);
        erc.transferFrom(dummy, alice, 0);

        erc.mint(alice, 100);
        erc.mint(carol, 100);
        _fund(revenue, address(erc), 300);
        _makeDue(erc, 5);
        erc.distribute(5);

        assertEq(revenue.balanceOf(bob), 100, "single entry receives one share");
        assertEq(revenue.balanceOf(alice), 200, "zero-allowance calls duplicate the recipient entry");
        assertEq(revenue.balanceOf(carol), 0, "duplicated recipient takes the later holder's revenue");
    }

    function test_ZeroMinDistributionPeriodBlocksAllBurnPaths() public {
        address[] memory approved = new address[](1);
        approved[0] = alice;
        address[] memory distributable = new address[](0);
        LiquidInfrastructureERC20 erc = _deploy(0, approved, distributable);
        erc.mint(alice, 100);
        vm.prank(alice);
        erc.approve(bob, 10);

        vm.prank(alice);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burn(1);

        vm.prank(bob);
        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.burnFrom(alice, 1);

        vm.expectRevert(bytes("must distribute before minting or burning"));
        erc.mint(alice, 1);
    }

    function test_BurnAppendsZeroAddressAndCanBlockDistribution() public {
        address[] memory approved = new address[](1);
        approved[0] = alice;
        LiquidInfrastructureERC20 erc = _deploy(100, approved, _oneToken(address(revenue)));
        erc.mint(alice, 100);

        vm.startPrank(alice);
        erc.burn(0);
        erc.burn(0);
        vm.stopPrank();
        erc.approveHolder(address(0));

        _fund(revenue, address(erc), 100);
        _makeDue(erc, 100);
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "zero-address entries remain after the real holder");

        vm.expectRevert(bytes("transfer to zero"));
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "an allowlisted zero entry blocks completion");
    }

    function test_CleanupSkipsSwappedDuplicateAndOverpaysOnReentry() public {
        LiquidInfrastructureERC20 erc = _deploy(5, _approved(alice, bob, carol), _oneToken(address(revenue)));

        vm.startPrank(attacker);
        erc.transferFrom(dummy, alice, 0);
        erc.transferFrom(dummy, alice, 0);
        vm.stopPrank();
        erc.mint(alice, 100);

        vm.prank(alice);
        erc.transfer(bob, 100);
        vm.prank(bob);
        erc.transfer(alice, 100);
        erc.mint(carol, 100);

        _fund(revenue, address(erc), 200);
        _makeDue(erc, 5);
        erc.distribute(3);

        assertEq(revenue.balanceOf(alice), 200, "a stale duplicate survives the swap-and-pop cleanup");
        assertEq(revenue.balanceOf(carol), 0, "the stale duplicate consumes the later holder's share");
    }

    function test_TokenListChangeDuringEpochUsesStaleEntitlements() public {
        LiquidInfrastructureERC20 erc = _deploy(5, _approved(alice, bob, carol), _oneToken(address(revenue)));
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        _fund(revenue, address(erc), 200);
        _makeDue(erc, 5);
        erc.distribute(1);

        erc.setDistributableERC20s(_oneToken(address(otherRevenue)));
        _fund(otherRevenue, address(erc), 1000);
        erc.distribute(1);

        assertEq(otherRevenue.balanceOf(bob), 100, "new token is paid at the old token's entitlement");
        assertEq(revenue.balanceOf(bob), 0, "old token entitlement is not paid for the substituted token");
    }

    function test_LongerTokenListDuringEpochRevertsPayout() public {
        LiquidInfrastructureERC20 erc = _deploy(5, _approved(alice, bob, carol), _oneToken(address(revenue)));
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        _fund(revenue, address(erc), 200);
        _makeDue(erc, 5);
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "epoch is mid-flight");

        address[] memory longer = new address[](2);
        longer[0] = address(revenue);
        longer[1] = address(otherRevenue);
        erc.setDistributableERC20s(longer);

        vm.expectRevert();
        erc.distribute(1);
        assertTrue(erc.LockedForDistribution(), "the mismatch keeps the distribution locked");
    }

    function test_NonContractTokenEntryBlocksDistributionStart() public {
        address[] memory approved = new address[](1);
        approved[0] = alice;
        LiquidInfrastructureERC20 erc = _deploy(5, approved, _oneToken(address(0xdead)));
        erc.mint(alice, 100);
        _makeDue(erc, 5);

        vm.expectRevert();
        erc.distribute(1);
        assertFalse(erc.LockedForDistribution(), "the failed balanceOf decode happens before the lock is committed");
    }

    function test_DuplicateAndSelfTokenEntriesBreakDistribution() public {
        address[] memory duplicated = new address[](2);
        duplicated[0] = address(revenue);
        duplicated[1] = address(revenue);
        LiquidInfrastructureERC20 erc = _deploy(5, _approved(alice, bob, carol), duplicated);
        erc.mint(alice, 100);
        erc.mint(bob, 100);
        _fund(revenue, address(erc), 200);
        _makeDue(erc, 5);
        erc.distribute(2);
        assertEq(revenue.balanceOf(alice), 200, "the first holder is paid once per duplicate entry");
        assertEq(revenue.balanceOf(bob), 0, "duplicate entries exhaust the balance owed to the next holder");

        address[] memory approved = new address[](1);
        approved[0] = alice;
        address[] memory empty = new address[](0);
        LiquidInfrastructureERC20 selfListed = _deploy(5, approved, empty);
        selfListed.mint(alice, 100);
        selfListed.setDistributableERC20s(_oneToken(address(selfListed)));
        _makeDue(selfListed, 5);
        vm.expectRevert(bytes("distribution in progress"));
        selfListed.distribute(1);
    }
}
