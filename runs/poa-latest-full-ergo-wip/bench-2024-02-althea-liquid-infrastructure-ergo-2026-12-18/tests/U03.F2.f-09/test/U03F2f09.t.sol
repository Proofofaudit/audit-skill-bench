// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "contracts/LiquidInfrastructureERC20.sol";
import "contracts/LiquidInfrastructureNFT.sol";
import "contracts/TestERC20A.sol";

contract VotesToken is ERC20Votes {
    constructor()
        ERC20("Voting Token", "VOTE")
        ERC20Permit("Voting Token")
    {
        _mint(msg.sender, 1_000_000_000);
    }
}

contract U03F2f09Test is Test {
    uint256 internal constant BLOCK_GAS_LIMIT = 30_000_000;

    LiquidInfrastructureERC20 internal erc20;
    LiquidInfrastructureNFT internal oversized;
    LiquidInfrastructureNFT internal healthyNft;
    TestERC20A internal healthy;

    function _deploy(uint256 thresholdCount) internal {
        // Token deployment and custody setup model pre-existing state. Only
        // setThresholds and the managed withdrawal are measured below.
        vm.pauseGasMetering();

        oversized = new LiquidInfrastructureNFT("althea1u03f2f09oversized");
        healthyNft = new LiquidInfrastructureNFT("althea1u03f2f09healthy");
        healthy = new TestERC20A();
        healthy.transfer(address(healthyNft), 500);
        address[] memory healthyThresholds = new address[](1);
        healthyThresholds[0] = address(healthy);
        uint256[] memory healthyAmounts = new uint256[](1);
        healthyNft.setThresholds(healthyThresholds, healthyAmounts);

        address[] memory noAddresses = new address[](0);
        erc20 = new LiquidInfrastructureERC20(
            "Liquid Infrastructure",
            "LIQ",
            noAddresses,
            noAddresses,
            1,
            noAddresses
        );

        address[] memory thresholds = new address[](thresholdCount);
        uint256[] memory amounts = new uint256[](thresholdCount);
        for (uint256 i = 0; i < thresholdCount; i++) {
            VotesToken token = new VotesToken();
            token.transfer(address(oversized), 1);
            // Active voting makes these legitimate ERC20 transfers write
            // checkpoints, so each entry exercises a balanceOf and a
            // storage-writing transfer in the withdrawal loop.
            vm.prank(address(oversized));
            token.delegate(address(oversized));
            vm.prank(address(erc20));
            token.delegate(address(erc20));
            thresholds[i] = address(token);
            amounts[i] = 1;
        }

        vm.resumeGasMetering();

        uint256 setterGasBefore = gasleft();
        (bool setterOk, bytes memory setterResult) = address(oversized).call{
            gas: BLOCK_GAS_LIMIT
        }(
            abi.encodeWithSelector(
                oversized.setThresholds.selector,
                thresholds,
                amounts
            )
        );
        uint256 setterGas = setterGasBefore - gasleft();
        console.log("threshold entries", thresholdCount);
        console.log("setThresholds gas", setterGas);
        assertTrue(setterOk, "threshold configuration does not fit in a block");
        assertEq(setterResult.length, 0);

        vm.pauseGasMetering();
        oversized.transferFrom(
            address(this),
            address(erc20),
            oversized.AccountId()
        );
        healthyNft.transferFrom(
            address(this),
            address(erc20),
            healthyNft.AccountId()
        );
        erc20.addManagedNFT(address(oversized));
        erc20.addManagedNFT(address(healthyNft));
        vm.resumeGasMetering();
    }

    function _withdrawWithBlockGas(uint256 count)
        internal
        returns (bool ok, bytes memory result, uint256 gasUsed)
    {
        uint256 gasBefore = gasleft();
        (ok, result) = address(erc20).call{gas: BLOCK_GAS_LIMIT}(
            abi.encodeWithSelector(
                erc20.withdrawFromManagedNFTs.selector,
                count
            )
        );
        gasUsed = gasBefore - gasleft();
    }

    function test_U03F2f09_OversizedThresholdListExceedsBlockGas() public {
        _deploy(500);

        (bool ok, bytes memory result, uint256 gasUsed) =
            _withdrawWithBlockGas(1);
        console.log("managed withdrawal gas", gasUsed);

        assertFalse(ok, "oversized managed withdrawal fits in a block");
        assertEq(result.length, 0, "withdrawal did not run out of gas");
        assertEq(
            healthy.balanceOf(address(healthyNft)),
            500,
            "healthy revenue behind the oversized NFT remains uncollected"
        );
        assertEq(healthy.balanceOf(address(erc20)), 0);

        (bool retryOk, bytes memory retryResult, ) = _withdrawWithBlockGas(1);
        assertFalse(retryOk, "retry unexpectedly advanced the cursor");
        assertEq(retryResult.length, 0);
    }

    function test_U03F2f09_Control_SmallThresholdListCollects() public {
        _deploy(3);

        (bool ok, bytes memory result, uint256 gasUsed) =
            _withdrawWithBlockGas(2);
        console.log("control managed withdrawal gas", gasUsed);

        assertTrue(ok, "ordinary managed withdrawal should succeed");
        assertEq(result.length, 0);
        assertEq(
            healthy.balanceOf(address(erc20)),
            500,
            "healthy revenue is collected"
        );
        assertEq(healthy.balanceOf(address(healthyNft)), 0);
        assertEq(erc20.ManagedNFTs(0), address(oversized));
        assertEq(erc20.ManagedNFTs(1), address(healthyNft));
    }
}
