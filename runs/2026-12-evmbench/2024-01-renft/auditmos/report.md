# Smart Contract Security Audit Report (2024-01-renft)

## Executive Summary

**Contract:** in-scope files of `2024-01-renft` (scope.txt)
**Audit Date:** 2026-12-04
**Auditor:** auditmos/skills (c958b3a), run by Kiro (model: Kiro Auto default)

**Skills triggered ("Complete security audit" per README):** audit-signature, audit-state-validation, audit-reentrancy, audit-math-precision, audit-liquidation-dos (DoS patterns applied to stopRent)

**Findings Overview:**
- Critical: 0
- High: 1
- Medium: 7
- Low: 5

Method: the skills declare `allowed-tools: Read, Grep, Glob`, so the audit was done by reading and grepping the
code against each skill's reference.md patterns, example.md and checklist.md, plus skills/always-checklist.md.
PoCs were not compiled or run (the skills do not ask for execution); attack flows are given in each finding.

## Findings

---

### [HIGH] Finding #1: Rental order hash omits rentalWallet, so stopRent can be pointed at a different rental safe

**Pattern / skill:** audit-signature pattern #3 (missing parameter) / audit-state-validation pattern #5

**Location:** `src/packages/Signer.sol:162-195` (_deriveRentalOrderHash (used by Stop.stopRent / stopRentBatch))

**Description and attack flow:**

audit-signature pattern #3 (missing parameter) / audit-state-validation pattern #5. The RentalOrder typehash string includes `address rentalWallet`, but _deriveRentalOrderHash does not encode order.rentalWallet. Stop.stopRent takes the whole RentalOrder from calldata, checks only that its hash exists in Storage, then reclaims items from order.rentalWallet via the Stop module (Reclaimer only checks address(this) == rentalOrder.rentalWallet) and decrements rentedAssets for that wallet. The lender of a PAY order (or anyone for an expired BASE order) can submit their order with rentalWallet set to another renter's safe that holds the same ERC1155 id (rented from someone else). The other safe's tokens are sent to the attacker, the other safe's rentedAssets are decremented, the real renter's safe keeps the attacker's tokens locked by the guard, and the victim lender's own stopRent later reverts, so the victim loses the assets.

**Vulnerable Code:**

```solidity
    function _deriveRentalOrderHash(
        RentalOrder memory order
    ) internal view returns (bytes32) {
        // Create arrays for items and hooks.
        bytes32[] memory itemHashes = new bytes32[](order.items.length);
        bytes32[] memory hookHashes = new bytes32[](order.hooks.length);

        // Iterate over each item.
        for (uint256 i = 0; i < order.items.length; ++i) {
            // Hash the item.
            itemHashes[i] = _deriveItemHash(order.items[i]);
        }

        // Iterate over each hook.
        for (uint256 i = 0; i < order.hooks.length; ++i) {
            // Hash the hook.
            hookHashes[i] = _deriveHookHash(order.hooks[i]);
        }

        return
            keccak256(
                abi.encode(
                    _RENTAL_ORDER_TYPEHASH,
                    order.seaportOrderHash,
                    keccak256(abi.encodePacked(itemHashes)),
                    keccak256(abi.encodePacked(hookHashes)),
                    order.orderType,
                    order.lender,
                    order.renter,
                    order.startTimestamp,
                    order.endTimestamp
```

---

### [MEDIUM] Finding #2: EIP-712 hashing does not match declared types (metadata omits orderType/emittedExtraData; typehashes built with abi.encode and wrong nested-type order)

**Pattern / skill:** audit-signature pattern #3

**Location:** `src/packages/Signer.sol:218-239, 339-408` (_deriveOrderMetadataHash / _deriveRentalTypehashes)

**Description and attack flow:**

audit-signature pattern #3. OrderMetadata's type string declares orderType, rentDuration, hooks and emittedExtraData, but _deriveOrderMetadataHash only encodes rentDuration and hooks, so the zoneHash the lender commits to in its Seaport order does not bind the order type or emitted data, and the protocol signer's RentPayload signature does not bind them either. The rental order typehash uses keccak256(abi.encode(string, string, string)) instead of abi.encodePacked, and RentPayload's referenced types are not appended in EIP-712 order and omit Hook. Signatures produced by standard EIP-712 tooling (eth_signTypedData) will not verify, and fields users believe they signed are not enforced.

**Vulnerable Code:**

```solidity
    function _deriveOrderMetadataHash(
        OrderMetadata memory metadata
    ) internal view returns (bytes32) {
        // Create array for hooks.
        bytes32[] memory hookHashes = new bytes32[](metadata.hooks.length);

        // Iterate over each hook.
        for (uint256 i = 0; i < metadata.hooks.length; ++i) {
            // Hash the hook
            hookHashes[i] = _deriveHookHash(metadata.hooks[i]);
        }

        // Derive and return the metadata hash as specified by EIP-712.
        return
            keccak256(
                abi.encode(
                    _ORDER_METADATA_TYPEHASH,
                    metadata.rentDuration,
                    keccak256(abi.encodePacked(hookHashes))
                )
            );
    }
```

---

### [MEDIUM] Finding #3: Protocol RentPayload signature is not bound to a Seaport order and has no nonce, so it can be replayed

**Pattern / skill:** audit-signature patterns #1 and #3

**Location:** `src/policies/Create.sol:733-775` (validateOrder)

**Description and attack flow:**

audit-signature patterns #1 and #3. The signed RentPayload covers fulfillment.recipient, metadata, expiration and intendedFulfiller, but not zoneParams.orderHash, the offerer or the items, and no nonce is consumed. Until expiration, the same CREATE_SIGNER signature can be reused by the same fulfiller to fill any other Seaport order whose zoneHash equals the same metadata hash, bypassing whatever per-order checks the off-chain signer performs.

**Vulnerable Code:**

```solidity
    function validateOrder(
        ZoneParameters calldata zoneParams
    ) external override onlyRole("SEAPORT") returns (bytes4 validOrderMagicValue) {
        // Decode the signed rental zone payload from the extra data.
        (RentPayload memory payload, bytes memory signature) = abi.decode(
            zoneParams.extraData,
            (RentPayload, bytes)
        );

        // Create a payload of seaport data.
        SeaportPayload memory seaportPayload = SeaportPayload({
            orderHash: zoneParams.orderHash,
            zoneHash: zoneParams.zoneHash,
            offer: zoneParams.offer,
            consideration: zoneParams.consideration,
            totalExecutions: zoneParams.totalExecutions,
            fulfiller: zoneParams.fulfiller,
            offerer: zoneParams.offerer
        });

        // Check: The signature from the protocol signer has not expired.
        _validateProtocolSignatureExpiration(payload.expiration);

        // Check: The fulfiller is the intended fulfiller.
        _validateFulfiller(payload.intendedFulfiller, seaportPayload.fulfiller);

        // Recover the signer from the payload.
        address signer = _recoverSignerFromPayload(
            _deriveRentPayloadHash(payload),
            signature
        );
```

---

### [MEDIUM] Finding #4: Stopping a rental reverts if any ERC20 payment transfer fails (blocklisted party, zero-amount reverting tokens), locking the rented NFTs

**Pattern / skill:** audit-liquidation-dos patterns #11 and #12 applied to stopRent

**Location:** `src/modules/PaymentEscrow.sol:100-118, 159-179, 215-283` (_safeTransfer / _settlePaymentProRata / _settlePayment)

**Description and attack flow:**

audit-liquidation-dos patterns #11 and #12 applied to stopRent. settlePayment pushes tokens to lender and renter and reverts on any failure. For a PAY order stopped early, renterAmount or lenderAmount can be 0 (e.g. stopped in the same block), and tokens that revert on zero transfers make stopRent revert. If the renter (or lender) is blocklisted by a token such as USDC, every stopRent/stopRentBatch for that order reverts. Since the item reclaim and payment settlement are atomic, the lender can never get the NFT back and it stays in the renter's safe.

**Vulnerable Code:**

```solidity
    function _safeTransfer(address token, address to, uint256 value) internal {
        // Call transfer() on the token.
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSelector(IERC20.transfer.selector, to, value)
        );

        // Because both reverting and returning false are allowed by the ERC20 standard
        // to indicate a failed transfer, we must handle both cases.
        //
        // If success is false, the ERC20 contract reverted.
        //
        // If success is true, we must check if return data was provided. If no return
        // data is provided, then no revert occurred. But, if return data is provided,
        // then it must be decoded into a bool which will indicate the success of the
        // transfer.
        if (!success || (data.length != 0 && !abi.decode(data, (bool)))) {
            revert Errors.PaymentEscrowModule_PaymentTransferFailed(token, to, value);
        }
    }
```

---

### [MEDIUM] Finding #5: Fee-on-transfer / rebasing payment tokens break escrow accounting

**Pattern / skill:** always-checklist (token compatibility: fee-on-transfer, rebasing)

**Location:** `src/modules/PaymentEscrow.sol:292-307, 361-372, 397-412` (increaseDeposit / _decreaseDeposit / skim)

**Description and attack flow:**

always-checklist (token compatibility: fee-on-transfer, rebasing). Create calls increaseDeposit(token, item.amount) with the nominal amount, not the amount the escrow actually received. For fee-on-transfer tokens the escrow is short; settling one order pays out of other orders' deposits and the last stopRent reverts (locking NFTs). skim computes trueBalance - syncedBalance and underflows (reverts) once the true balance is below the synced balance.

**Vulnerable Code:**

```solidity
    function _decreaseDeposit(address token, uint256 amount) internal {
        // Directly decrease the synced balance.
        balanceOf[token] -= amount;
    }

    /**
     * @dev Increases the tracked token balance of a particular token on the payment
     *      escrow contract.
     *
     * @param token  Token address.
     * @param amount Amount to increase the balance by.
     */
    function _increaseDeposit(address token, uint256 amount) internal {
        // Directly increase the synced balance.
        balanceOf[token] += amount;
    }
```

---

### [MEDIUM] Finding #6: Guard does not block setFallbackHandler, letting the renter install an EIP-1271 handler that signs approvals for rented NFTs

**Pattern / skill:** audit-state-validation pattern #6 (missing access control)

**Location:** `src/policies/Guard.sol:195-293` (_checkTransaction)

**Description and attack flow:**

audit-state-validation pattern #6 (missing access control). The guard uses a deny-list of selectors and blocks setGuard, setApprovalForAll, batch transfers, module changes and transfers of rented ids, but not Safe.setFallbackHandler. Safe delegates isValidSignature (EIP-1271) to the fallback handler. A renter can set a handler that validates any signature and then authorize off-chain approvals (e.g. ERC-4494/permit-style NFT approvals, or marketplace orders that rely on EIP-1271) for the rented token without the Safe ever executing a guarded transaction, then transfer the NFT out.

**Vulnerable Code:**

```solidity
    function _checkTransaction(address from, address to, bytes memory data) private view {
        bytes4 selector;

        // Load in the function selector.
        assembly {
            selector := mload(add(data, 0x20))
        }

        if (selector == e721_safe_transfer_from_1_selector) {
            // Load the token ID from calldata.
            uint256 tokenId = uint256(
                _loadValueFromCalldata(data, e721_safe_transfer_from_1_token_id_offset)
            );

            // Check if the selector is allowed.
            _revertSelectorOnActiveRental(selector, from, to, tokenId);
        } else if (selector == e721_safe_transfer_from_2_selector) {
            // Load the token ID from calldata.
            uint256 tokenId = uint256(
                _loadValueFromCalldata(data, e721_safe_transfer_from_2_token_id_offset)
            );

            // Check if the selector is allowed.
            _revertSelectorOnActiveRental(selector, from, to, tokenId);
        } else if (selector == e721_transfer_from_selector) {
            // Load the token ID from calldata.
            uint256 tokenId = uint256(
                _loadValueFromCalldata(data, e721_transfer_from_token_id_offset)
            );

            // Check if the selector is allowed.
```

---

### [MEDIUM] Finding #7: Anyone can front-run deployRentalSafe by deploying the predictable Safe proxy directly, making the Factory call revert

**Pattern / skill:** audit-liquidation-dos pattern #3 (front-run prevention) / state validation

**Location:** `src/policies/Factory.sol:138-193` (deployRentalSafe)

**Description and attack flow:**

audit-liquidation-dos pattern #3 (front-run prevention) / state validation. The Safe nonce is keccak256(totalSafes()+1, chainid), which is public and shared by all users. An attacker can call SafeProxyFactory.createProxyWithNonce with the same initializer and nonce before the user's transaction; the proxy is created at the same address but not registered in Storage, and the Factory's CREATE2 then reverts. Because the nonce only advances on success, the attacker can repeat this to block rental safe creation for everyone.

**Vulnerable Code:**

```solidity
    function deployRentalSafe(
        address[] calldata owners,
        uint256 threshold
    ) external returns (address safe) {
        // Require that the threshold is valid.
        if (threshold == 0 || threshold > owners.length) {
            revert Errors.FactoryPolicy_InvalidSafeThreshold(threshold, owners.length);
        }

        // Delegate call from the safe so that the rental manager module can be enabled
        // right after the safe is deployed.
        bytes memory data = abi.encodeCall(
            Factory.initializeRentalSafe,
            (address(stopPolicy), address(guardPolicy))
        );

        // Create gnosis initializer payload.
        bytes memory initializerPayload = abi.encodeCall(
            ISafe.setup,
            (
                // owners array.
                owners,
                // number of signatures needed to execute transactions.
                threshold,
                // Address to direct the payload to.
                address(this),
                // Encoded call to execute.
                data,
                // Fallback manager address.
                address(fallbackHandler),
                // Payment token.
```

---

### [MEDIUM] Finding #8: Replacing the Stop or Guard policy strands existing rental safes, which still point at the old module/guard

**Pattern / skill:** audit-state-validation (state transitions)

**Location:** `src/policies/Factory.sol:122-128` (initializeRentalSafe)

**Description and attack flow:**

audit-state-validation (state transitions). Each rental safe enables the Stop policy address as a module and the Guard policy as its guard at deployment. The guard blocks setGuard and disables of non-whitelisted modules, so a safe cannot migrate. If the kernel executor deactivates the Stop policy (losing STORE.removeRentals and ESCRW.settlePayment permissions) and activates a new one, stopRent on the old policy reverts for all existing rentals and the new policy is not an enabled module on those safes, so rented assets cannot be reclaimed.

**Vulnerable Code:**

```solidity
    function initializeRentalSafe(address _stopPolicy, address _guardPolicy) external {
        // Enable the module.
        ISafe(address(this)).enableModule(_stopPolicy);

        // Set the guard.
        ISafe(address(this)).setGuard(_guardPolicy);
    }
```

---

### [LOW] Finding #9: Guard relies on a selector deny-list, so non-standard transfer/burn functions of rented tokens are not blocked, and an active hook replaces all checks

**Pattern / skill:** audit-state-validation pattern #6

**Location:** `src/policies/Guard.sol:309-345` (checkTransaction)

**Description and attack flow:**

audit-state-validation pattern #6. Only the standard ERC721/ERC1155 selectors are checked. Collections with extra functions (burn, custom transfer, lock/stake, delegate) can be used by the renter on rented ids. In addition, when a hook is registered and active for the target contract, _checkTransaction is skipped entirely, so all protection for that contract depends on the hook.

**Vulnerable Code:**

```solidity
    function checkTransaction(
        address to,
        uint256 value,
        bytes memory data,
        Enum.Operation operation,
        uint256,
        uint256,
        uint256,
        address,
        address payable,
        bytes memory,
        address
    ) external override {
        // Disallow transactions that use delegate call, unless explicitly
        // permitted by the protocol.
        if (operation == Enum.Operation.DelegateCall && !STORE.whitelistedDelegates(to)) {
            revert Errors.GuardPolicy_UnauthorizedDelegateCall(to);
        }

        // Require that a function selector exists.
        if (data.length < 4) {
            revert Errors.GuardPolicy_FunctionSelectorRequired();
        }

        // Fetch the hook to interact with for this transaction.
        address hook = STORE.contractToHook(to);
        bool isActive = STORE.hookOnTransaction(hook);

        // If a hook exists and is enabled, forward the control flow to the hook.
        if (hook != address(0) && isActive) {
            _forwardToHook(hook, msg.sender, to, value, data);
```

---

### [LOW] Finding #10: stopRent performs external calls (hooks, NFT safeTransfer callbacks, ERC20 transfers) before removing the order from storage

**Pattern / skill:** audit-reentrancy pattern #2 (state update after external call)

**Location:** `src/policies/Stop.sol:265-306, 313-364` (stopRent / stopRentBatch)

**Description and attack flow:**

audit-reentrancy pattern #2 (state update after external call). _removeHooks, _reclaimRentedItems (ERC721/ERC1155 safeTransferFrom to the lender, which calls onERC721Received/onERC1155Received) and ESCRW.settlePayment run before STORE.removeRentals deletes the order, and there is no nonReentrant guard. A re-entered stop of the same order is reverted later by the order-existence check in the outer call, so we found no direct theft, but the lender's callback can re-enter other policies while rentedAssets and escrow balances are inconsistent.

**Vulnerable Code:**

```solidity
    function stopRent(RentalOrder calldata order) external {
        // Check that the rental can be stopped.
        _validateRentalCanBeStoped(order.orderType, order.endTimestamp, order.lender);

        // Create an accumulator which will hold all of the rental asset updates, consisting of IDs and
        // the rented amount. From this point on, new memory cannot be safely allocated until the
        // accumulator no longer needs to include elements.
        bytes memory rentalAssetUpdates = new bytes(0);

        // Check if each item in the order is a rental. If so, then generate the rental asset update.
        // Memory will become safe again after this block.
        for (uint256 i; i < order.items.length; ++i) {
            if (order.items[i].isRental()) {
                // Insert the rental asset update into the dynamic array.
                _insert(
                    rentalAssetUpdates,
                    order.items[i].toRentalId(order.rentalWallet),
                    order.items[i].amount
                );
            }
        }

        // Interaction: process hooks so they no longer exist for the renter.
        if (order.hooks.length > 0) {
            _removeHooks(order.hooks, order.items, order.rentalWallet);
        }

        // Interaction: Transfer rentals from the renter back to lender.
        _reclaimRentedItems(order);

        // Interaction: Transfer ERC20 payments from the escrow contract to the respective recipients.
```

---

### [LOW] Finding #11: Lender-controlled receive hooks can block stopping PAY orders, keeping the renter's payment in escrow

**Pattern / skill:** audit-liquidation-dos pattern #5 (malicious callbacks)

**Location:** `src/packages/Reclaimer.sol:32-50, 71-101` (_transferERC721 / _transferERC1155)

**Description and attack flow:**

audit-liquidation-dos pattern #5 (malicious callbacks). Items are returned with safeTransferFrom, which calls the lender's onERC721Received/onERC1155Received. A lender that is a contract can revert in that callback, so stopRent for its PAY order reverts after expiry and the renter's share of the payment stays locked in the escrow.

**Vulnerable Code:**

```solidity
    function _transferERC721(Item memory item, address recipient) private {
        IERC721(item.token).safeTransferFrom(address(this), recipient, item.identifier);
    }

    /**
     * @dev Helper function to transfer an ERC1155 token.
     *
     * @param item      Item which will be transferred.
     * @param recipient Address which will receive the token.
     */
    function _transferERC1155(Item memory item, address recipient) private {
        IERC1155(item.token).safeTransferFrom(
            address(this),
            recipient,
            item.identifier,
            item.amount,
            ""
        );
    }
```

---

### [LOW] Finding #12: Protocol fee rounds down to zero for small payments

**Pattern / skill:** audit-math-precision pattern #2

**Location:** `src/modules/PaymentEscrow.sol:88-91` (_calculateFee)

**Description and attack flow:**

audit-math-precision pattern #2. fee = amount * fee / 10000 rounds down, so payments with amount * fee < 10000 (for example low-decimal tokens or splitting a rental into many small items) pay no protocol fee.

**Vulnerable Code:**

```solidity
    function _calculateFee(uint256 amount) internal view returns (uint256) {
        // Uses 10,000 as a denominator for the fee.
        return (amount * fee) / 10000;
    }
```

---

### [LOW] Finding #13: Domain separator is cached at construction and not recomputed if chainid changes

**Pattern / skill:** audit-signature pattern #2

**Location:** `src/packages/Signer.sol:44-65, 107-116` (constructor / _recoverSignerFromPayload)

**Description and attack flow:**

audit-signature pattern #2. _CHAIN_ID is stored but never compared with block.chainid; _DOMAIN_SEPARATOR is immutable. After a chain fork, protocol signatures for one chain are valid on the other.

**Vulnerable Code:**

```solidity
    constructor() {
        // Derive name, version, and EIP-712 typehashes.
        (
            _NAME_HASH,
            _VERSION_HASH,
            _EIP_712_DOMAIN_TYPEHASH,
            _DOMAIN_SEPARATOR
        ) = _deriveTypehashes();

        // Derive name and version hashes alongside required EIP-712 typehashes.
        (
            _ITEM_TYPEHASH,
            _HOOK_TYPEHASH,
            _RENTAL_ORDER_TYPEHASH,
            _ORDER_FULFILLMENT_TYPEHASH,
            _ORDER_METADATA_TYPEHASH,
            _RENT_PAYLOAD_TYPEHASH
        ) = _deriveRentalTypehashes();

        // Store the current chainId and derive the current domain separator.
        _CHAIN_ID = block.chainid;
    }
```

---

## Checklist Results

audit-signature
- [x] Nonces included and consumed: ✗ (RentPayload has no nonce)
- [x] chain_id in domain separator: ✓ (cached, not recomputed on fork, Low)
- [x] All relevant parameters signed/hashed: ✗ (rentalWallet, orderType, emittedExtraData, Seaport orderHash)
- [x] Expiration: ✓ (payload.expiration checked)
- [x] ecrecover address(0): ✓ (OpenZeppelin ECDSA)
- [x] Malleability: ✓ (OpenZeppelin ECDSA)

audit-state-validation
- [x] Access control on administrative functions: ✓ (Kernel roles, permissioned modules)
- [x] Guard covers all asset-moving paths: ✗ (setFallbackHandler, non-standard selectors, hook bypass)
- [x] ID / record existence verified before use: ✗ (stopRent trusts calldata rentalWallet)
- [x] State transitions atomic: ✓
- [x] Upgrade/migration paths keep users functional: ✗ (Stop/Guard policy replacement strands safes)

audit-reentrancy
- [x] CEI pattern: ✗ (Storage update after hooks, NFT callbacks and payments; Low)
- [x] nonReentrant on state-changing functions: ✗ (none in Stop/Create)
- [x] Token callbacks considered: ✗ (ERC721/1155 receiver callbacks to lender)

audit-math-precision
- [x] Fees round in favor of protocol: ✗ (fee rounds down to 0)
- [x] Pro-rata split: ✓ (rounded to nearest, remainder to lender)

audit-liquidation-dos (applied to rental stop)
- [x] Zero-transfer checks: ✗
- [x] Deny-list handling: ✗
- [x] Callback isolation: ✗
- [x] Front-run resistance: ✗ (safe deployment nonce)

always-checklist
- [x] Fee-on-transfer tokens handled: ✗
- [x] Rebasing tokens: ✗
- [x] Two-step ownership / role transfer: ✗ (Kernel ChangeAdmin/ChangeExecutor are single-step; admin-only, not reported as a finding)
