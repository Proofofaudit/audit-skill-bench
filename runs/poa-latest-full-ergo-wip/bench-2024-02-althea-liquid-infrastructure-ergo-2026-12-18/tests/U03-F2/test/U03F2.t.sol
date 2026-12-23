// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/LiquidInfrastructureERC20.sol";

contract BoolRevenueToken {
    mapping(address => uint256) public balanceOf;

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract NoBoolRevenueToken {
    mapping(address => uint256) public balanceOf;

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
    }
}

contract FeeRevenueToken {
    mapping(address => uint256) public balanceOf;

    function seed(address to, uint256 amount) external {
        balanceOf[to] = amount;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        uint256 fee = amount / 100;
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount - fee;
        return true;
    }
}

contract NoReceiver {
    // Deliberately has neither ERC721 receiver nor NFT management functions.
}

contract NftFactory {
    LiquidInfrastructureNFT public nft;

    constructor(string memory accountName) {
        nft = new LiquidInfrastructureNFT(accountName);
    }
}

contract ConstructorReceiver {
    constructor(LiquidInfrastructureNFT nft, address from) {
        nft.safeTransferFrom(from, address(this), 1, "");
    }
}

contract ConstructorReceiverFactory {
    LiquidInfrastructureNFT public immutable nft;
    address public immutable from;

    constructor(LiquidInfrastructureNFT _nft, address _from) {
        nft = _nft;
        from = _from;
    }

    function predict(bytes32 salt) public view returns (address) {
        bytes32 initHash = keccak256(
            abi.encodePacked(
                type(ConstructorReceiver).creationCode,
                abi.encode(nft, from)
            )
        );
        bytes32 packed = keccak256(
            abi.encodePacked(bytes1(0xff), address(this), salt, initHash)
        );
        return address(uint160(uint256(packed)));
    }

    function deploy(bytes32 salt) external returns (address) {
        return address(new ConstructorReceiver{salt: salt}(nft, from));
    }
}

contract U03F2Test is Test {
    LiquidInfrastructureNFT internal nft;

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1testaccount");
    }

    function _one(address token) internal pure returns (address[] memory tokens) {
        tokens = new address[](1);
        tokens[0] = token;
    }

    function test_standardBoolTokenWithdrawalSucceeds() public {
        BoolRevenueToken token = new BoolRevenueToken();
        token.seed(address(nft), 500);

        nft.withdrawBalancesTo(_one(address(token)), address(this));

        assertEq(token.balanceOf(address(nft)), 0);
        assertEq(token.balanceOf(address(this)), 500);
    }

    function test_noBoolTokenWithdrawalRevertsAndLeavesBalance() public {
        NoBoolRevenueToken token = new NoBoolRevenueToken();
        token.seed(address(nft), 500);

        vm.expectRevert();
        nft.withdrawBalancesTo(_one(address(token)), address(this));

        assertEq(token.balanceOf(address(nft)), 500);
        assertEq(token.balanceOf(address(this)), 0);
    }

    function test_feeTokenEventOverstatesDeliveredAmount() public {
        FeeRevenueToken token = new FeeRevenueToken();
        token.seed(address(nft), 10_000);
        address recipient = address(0xBEEF);

        vm.recordLogs();
        nft.withdrawBalancesTo(_one(address(token)), recipient);

        assertEq(token.balanceOf(recipient), 9_900);
        Vm.Log[] memory entries = vm.getRecordedLogs();
        bytes32 topic = keccak256(
            "SuccessfulWithdrawal(address,address[],uint256[])"
        );
        bool found;
        for (uint256 i = 0; i < entries.length; i++) {
            if (entries[i].topics[0] == topic) {
                (, , uint256[] memory amounts) = abi.decode(
                    entries[i].data,
                    (address, address[], uint256[])
                );
                assertEq(amounts[0], 10_000);
                found = true;
            }
        }
        assertTrue(found);
    }

    function test_transferFromCanLockNftInNonReceiverContract() public {
        NoReceiver recipient = new NoReceiver();

        nft.transferFrom(address(this), address(recipient), 1);

        assertEq(nft.ownerOf(1), address(recipient));
        vm.expectRevert();
        nft.transferFrom(address(recipient), address(this), 1);
    }

    function test_safeTransferSkipsReceiverCheckDuringConstruction() public {
        ConstructorReceiverFactory factory = new ConstructorReceiverFactory(
            nft,
            address(this)
        );
        bytes32 salt = bytes32(uint256(1));
        address predicted = factory.predict(salt);

        nft.approve(predicted, 1);
        address deployed = factory.deploy(salt);

        assertEq(deployed, predicted);
        assertEq(nft.ownerOf(1), predicted);
        assertGt(predicted.code.length, 0);
    }

    function test_factoryDeployerCanBeLeftWithoutNftControl() public {
        NftFactory factory = new NftFactory("althea1factoryaccount");
        LiquidInfrastructureNFT deployed = factory.nft();

        assertEq(deployed.ownerOf(1), address(factory));
        vm.expectRevert();
        deployed.transferFrom(address(factory), address(this), 1);
    }

    function test_invalidThresholdEntryBlocksManagedWithdrawals() public {
        BoolRevenueToken token = new BoolRevenueToken();
        LiquidInfrastructureNFT badNft = new LiquidInfrastructureNFT(
            "althea1badthresholds"
        );
        LiquidInfrastructureNFT goodNft = new LiquidInfrastructureNFT(
            "althea1goodthresholds"
        );
        token.seed(address(goodNft), 100);

        address[] memory badTokens = _one(address(0));
        uint256[] memory badAmounts = new uint256[](1);
        badNft.setThresholds(badTokens, badAmounts);

        address[] memory goodTokens = _one(address(token));
        uint256[] memory goodAmounts = new uint256[](1);
        goodNft.setThresholds(goodTokens, goodAmounts);

        address[] memory empty = new address[](0);
        LiquidInfrastructureERC20 erc20 = new LiquidInfrastructureERC20(
            "Liquid Share",
            "LSHARE",
            empty,
            empty,
            0,
            empty
        );

        badNft.transferFrom(address(this), address(erc20), 1);
        goodNft.transferFrom(address(this), address(erc20), 1);
        erc20.addManagedNFT(address(badNft));
        erc20.addManagedNFT(address(goodNft));

        vm.expectRevert();
        erc20.withdrawFromManagedNFTs(2);
        assertEq(token.balanceOf(address(goodNft)), 100);

        erc20.releaseManagedNFT(address(badNft), address(this));
        erc20.withdrawFromManagedNFTs(2);
        assertEq(token.balanceOf(address(erc20)), 100);
        assertEq(token.balanceOf(address(goodNft)), 0);
    }
}