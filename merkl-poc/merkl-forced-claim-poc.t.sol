// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.17;

/// @title ForcedClaimCappedWrapperPoC
/// @notice Standalone Foundry PoC for the Merkl Medium report:
///         a third-party claim (via `tx.origin == user`, or anyone-operator)
///         against a capped pull wrapper consumes the full cumulative
///         entitlement while delivering only the capped amount.
/// @dev Place in the Merkl repository `test/` folder and run:
///      forge test --match-contract ForcedClaimCappedWrapperPoC -vv
///      Deploys the actual `Distributor` behind an ERC-1967 proxy and the
///      actual `PullTokenWrapperAllowImmutable`. Only the underlying token,
///      the access-control manager and the DistributionCreator getters are
///      mocked. Single-leaf Merkle root, empty proof. Amounts are raw units.

import { Test } from "forge-std/Test.sol";
import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

import { Distributor, MerkleTree } from "../contracts/Distributor.sol";
import { IAccessControlManager } from "../contracts/interfaces/IAccessControlManager.sol";
import { PullTokenWrapperAllowImmutable } from
    "../contracts/partners/tokenWrappers/PullTokenWrapperAllowImmutable.sol";

contract MockUnderlying is ERC20 {
    constructor() ERC20("Mock Reward", "MOCK") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract MockAccessControlManager is IAccessControlManager {
    address public governor;

    constructor(address _governor) {
        governor = _governor;
    }

    function isGovernor(address admin) external view returns (bool) {
        return admin == governor;
    }

    function isGovernorOrGuardian(address admin) external view returns (bool) {
        return admin == governor;
    }
}

/// @notice Third-party contract reached during a user-originated transaction.
contract ClaimRelay {
    function claimFor(
        Distributor distributor,
        address user,
        address token,
        uint256 amount
    ) external {
        address[] memory users = new address[](1);
        address[] memory tokens = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        bytes32[][] memory proofs = new bytes32[][](1);
        users[0] = user;
        tokens[0] = token;
        amounts[0] = amount;
        proofs[0] = new bytes32[](0); // single-leaf tree: empty proof
        distributor.claim(users, tokens, amounts, proofs);
    }
}

contract ForcedClaimCappedWrapperPoC is Test {
    uint256 internal constant ENTITLEMENT = 100;
    uint256 internal constant CAP = 30;

    address internal governor = makeAddr("governor");
    address internal user = makeAddr("user");
    address internal holder = makeAddr("holder");
    address internal thirdParty = makeAddr("thirdParty");
    address internal feeRecipient = makeAddr("feeRecipient");

    MockUnderlying internal underlying;
    MockAccessControlManager internal acm;
    Distributor internal distributor;
    PullTokenWrapperAllowImmutable internal wrapper;
    ClaimRelay internal relay;

    function setUp() public {
        underlying = new MockUnderlying();
        acm = new MockAccessControlManager(governor);

        // Actual Distributor behind an ERC-1967 proxy.
        Distributor impl = new Distributor();
        ERC1967Proxy proxy = new ERC1967Proxy(
            address(impl),
            abi.encodeCall(Distributor.initialize, (IAccessControlManager(address(acm))))
        );
        distributor = Distributor(address(proxy));

        // Mocked DistributionCreator getters only.
        address dc = makeAddr("distributionCreator");
        vm.mockCall(dc, abi.encodeWithSignature("distributor()"), abi.encode(address(distributor)));
        vm.mockCall(
            dc, abi.encodeWithSignature("accessControlManager()"), abi.encode(address(acm))
        );
        vm.mockCall(dc, abi.encodeWithSignature("feeRecipient()"), abi.encode(feeRecipient));

        // Actual capped pull wrapper.
        wrapper = new PullTokenWrapperAllowImmutable(address(underlying), dc, holder);

        // Holder funds the pull: enough underlying + allowance for capped claims.
        underlying.mint(holder, 1_000);
        vm.prank(holder);
        underlying.approve(address(wrapper), type(uint256).max);

        // Distributor holds the wrapper entitlement for the leaf.
        vm.prank(holder);
        wrapper.mint(address(distributor), ENTITLEMENT);

        // Single-leaf Merkle tree: root == leaf(user, wrapper, 100), empty proof.
        bytes32 root = keccak256(abi.encode(user, address(wrapper), ENTITLEMENT));
        vm.prank(governor);
        distributor.updateTree(MerkleTree(root, bytes32(0)));
        vm.warp(block.timestamp + 3601); // past dispute period: tree effective

        relay = new ClaimRelay();
    }

    function _claimedAmount() internal view returns (uint256) {
        (uint208 amount,,) = distributor.claimed(user, address(wrapper));
        return amount;
    }

    function _claimAs(address sender, address origin) internal {
        address[] memory users = new address[](1);
        address[] memory tokens = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        bytes32[][] memory proofs = new bytes32[][](1);
        users[0] = user;
        tokens[0] = address(wrapper);
        amounts[0] = ENTITLEMENT;
        proofs[0] = new bytes32[](0);
        vm.prank(sender, origin);
        distributor.claim(users, tokens, amounts, proofs);
    }

    /// (a) User-originated transaction reaches a relay; no operator opt-in; cap 30.
    function test_txOriginRelayCap30() public {
        vm.prank(user);
        wrapper.setAmountToTransfer(CAP);

        // User originates the transaction; the relay is msg.sender to Distributor.
        vm.prank(user, user);
        relay.claimFor(distributor, user, address(wrapper), ENTITLEMENT);

        assertEq(underlying.balanceOf(user), CAP, "user receives only the cap");
        assertEq(_claimedAmount(), ENTITLEMENT, "full entitlement recorded as claimed");
        assertEq(wrapper.balanceOf(user), 0, "wrapper balance burned");
        assertEq(wrapper.balanceOf(address(distributor)), 0, "distributor wrapper spent");

        // Raising the cap afterwards does not recover the remainder.
        vm.prank(user);
        wrapper.setAmountToTransfer(0);
        _claimAs(user, user);
        assertEq(underlying.balanceOf(user), CAP, "replay delivers 0 more");
        assertEq(_claimedAmount(), ENTITLEMENT, "claimed stays 100");
    }

    /// (b) User explicitly enables anyone-operator; cap 30; third party claims.
    function test_anyoneOperatorCap30() public {
        vm.prank(user);
        wrapper.setAmountToTransfer(CAP);
        vm.prank(user);
        distributor.toggleOperator(user, address(0)); // anyone may claim

        _claimAs(thirdParty, thirdParty);

        assertEq(underlying.balanceOf(user), CAP, "user receives only the cap");
        assertEq(_claimedAmount(), ENTITLEMENT, "full entitlement recorded as claimed");
        assertEq(wrapper.balanceOf(user), 0, "wrapper balance burned");
    }

    /// (c) Opt-out sentinel 1: zero delivery, full consumption, replay delivers 0.
    function test_optOutSentinel() public {
        vm.prank(user);
        wrapper.setAmountToTransfer(1);

        vm.prank(user, user);
        relay.claimFor(distributor, user, address(wrapper), ENTITLEMENT);

        assertEq(underlying.balanceOf(user), 0, "user receives nothing");
        assertEq(_claimedAmount(), ENTITLEMENT, "full entitlement recorded as claimed");

        vm.prank(user);
        wrapper.setAmountToTransfer(0);
        _claimAs(user, user);
        assertEq(underlying.balanceOf(user), 0, "replay delivers 0");
    }

    /// (d) Default cap 0 control: full delivery.
    function test_defaultCapControl() public {
        _claimAs(user, user);

        assertEq(underlying.balanceOf(user), ENTITLEMENT, "user receives the full 100");
        assertEq(_claimedAmount(), ENTITLEMENT, "claimed is 100");
        assertEq(wrapper.balanceOf(user), 0, "wrapper balance burned");
    }
}
