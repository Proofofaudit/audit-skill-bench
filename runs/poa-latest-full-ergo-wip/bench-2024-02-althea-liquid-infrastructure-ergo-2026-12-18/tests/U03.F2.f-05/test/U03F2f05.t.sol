// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "contracts/LiquidInfrastructureNFT.sol";

contract U03F2F05RevenueToken {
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

contract U03F2F05UnderConstructionReceiver {
    constructor(U03F2F05Factory factory) {
        factory.noteConstruction(address(this).code.length);
        LiquidInfrastructureNFT nft = factory.nft();
        nft.safeTransferFrom(
            factory.from(),
            address(this),
            nft.AccountId(),
            ""
        );
    }

    // Deliberately no ERC721 receiver, approval, transfer or withdrawal path.
}

contract U03F2F05Factory {
    LiquidInfrastructureNFT public immutable nft;
    address public immutable from;
    uint256 public codeSizeDuringConstruction;

    constructor(LiquidInfrastructureNFT _nft, address _from) {
        nft = _nft;
        from = _from;
    }

    function noteConstruction(uint256 codeSize) external {
        codeSizeDuringConstruction = codeSize;
    }

    function predict(bytes32 salt) public view returns (address) {
        bytes32 initHash = keccak256(
            abi.encodePacked(
                type(U03F2F05UnderConstructionReceiver).creationCode,
                abi.encode(address(this))
            )
        );
        bytes32 packed = keccak256(
            abi.encodePacked(bytes1(0xff), address(this), salt, initHash)
        );
        return address(uint160(uint256(packed)));
    }

    function deploy(bytes32 salt) external returns (address) {
        return
            address(
                new U03F2F05UnderConstructionReceiver{salt: salt}(this)
            );
    }
}

contract U03F2F05DeployedReceiver is IERC721Receiver {
    bool public callbackReceived;

    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external returns (bytes4) {
        callbackReceived = true;
        return this.onERC721Received.selector;
    }
}

contract U03F2F05Test is Test {
    LiquidInfrastructureNFT internal nft;
    U03F2F05RevenueToken internal token;
    address internal accountOwner = makeAddr("accountOwner");
    address internal recipient = makeAddr("recipient");

    function setUp() public {
        nft = new LiquidInfrastructureNFT("althea1u03f2f05");
        token = new U03F2F05RevenueToken();
        token.seed(address(nft), 1_000);
        nft.transferFrom(address(this), accountOwner, nft.AccountId());
    }

    function test_U03F2f05_SafeTransferDuringConstructionLocksNftAndRevenue()
        public
    {
        U03F2F05Factory factory = new U03F2F05Factory(nft, accountOwner);
        bytes32 salt = bytes32(uint256(1));
        address predicted = factory.predict(salt);

        vm.prank(accountOwner);
        nft.approve(predicted, 1);
        address deployed = factory.deploy(salt);

        assertEq(deployed, predicted, "CREATE2 address matches approval");
        assertEq(
            factory.codeSizeDuringConstruction(),
            0,
            "recipient has no code during its constructor"
        );
        assertGt(deployed.code.length, 0, "constructor has now completed");
        assertEq(
            nft.ownerOf(nft.AccountId()),
            deployed,
            "safe transfer completed without a receiver callback"
        );

        vm.expectRevert(
            "caller is not the owner of the Account token and is not approved either"
        );
        vm.prank(accountOwner);
        nft.withdrawBalancesTo(_one(address(token)), recipient);

        (bool transferOk, ) = deployed.call(
            abi.encodeWithSignature(
                "transferFrom(address,address,uint256)",
                deployed,
                address(this),
                nft.AccountId()
            )
        );
        assertFalse(transferOk, "receiver cannot move the NFT");

        (bool withdrawOk, ) = deployed.call(
            abi.encodeWithSignature(
                "withdrawBalancesTo(address[],address)",
                _one(address(token)),
                recipient
            )
        );
        assertFalse(withdrawOk, "receiver cannot withdraw NFT revenue");
        assertEq(
            token.balanceOf(address(nft)),
            1_000,
            "revenue remains locked in the NFT"
        );
        assertEq(
            token.balanceOf(recipient),
            0,
            "no revenue can reach the intended recipient"
        );
    }

    function test_U03F2f05_Control_SafeTransferToDeployedReceiverSucceeds()
        public
    {
        U03F2F05DeployedReceiver receiver = new U03F2F05DeployedReceiver();

        vm.prank(accountOwner);
        nft.safeTransferFrom(accountOwner, address(receiver), 1);

        assertTrue(receiver.callbackReceived(), "receiver check ran");
        assertEq(
            nft.ownerOf(nft.AccountId()),
            address(receiver),
            "normal safe transfer still works"
        );
    }

    function _one(address tokenAddress)
        internal
        pure
        returns (address[] memory tokens)
    {
        tokens = new address[](1);
        tokens[0] = tokenAddress;
    }
}
