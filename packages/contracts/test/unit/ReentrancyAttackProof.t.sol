// SPDX-License-Identifier: MIT
/// @author VJR <vjr.joseroberto@gmail.com>
pragma solidity 0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {DiamondHelper} from "../helpers/DiamondHelper.sol";
import {ERC1155Facet} from "../../src/facets/token/ERC1155Facet.sol";
import {SupplyFacet} from "../../src/facets/token/SupplyFacet.sol";
import {AssetManagerFacet} from "../../src/facets/token/AssetManagerFacet.sol";
import {AccessControlFacet} from "../../src/facets/security/AccessControlFacet.sol";
import {IAssetManager} from "../../src/interfaces/token/IAssetManager.sol";
import {IERC1155Receiver} from "@openzeppelin/contracts/token/ERC1155/IERC1155Receiver.sol";

/// @notice Malicious receiver that attempts reentrancy.
///         When the Diamond has ReentrancyGuard (nonReentrant),
///         the second call reverts — proving the fix works.
contract DrainingReceiver is IERC1155Receiver {
    ERC1155Facet diamond;
    address victim;
    address lootTo;
    uint256 tokenId;
    bool attackDone;

    constructor(address _diamond) {
        diamond = ERC1155Facet(_diamond);
    }

    function setAttack(address _victim, address _lootTo, uint256 _tokenId) external {
        victim = _victim;
        lootTo = _lootTo;
        tokenId = _tokenId;
        attackDone = false;
    }

    function onERC1155Received(address, address, uint256, uint256, bytes calldata) external returns (bytes4) {
        if (!attackDone) {
            attackDone = true;
            uint256 remaining = diamond.balanceOf(victim, tokenId);
            // This reentrant call will REVERT because of ReentrancyGuard
            diamond.safeTransferFrom(victim, lootTo, tokenId, remaining, "");
        }
        return IERC1155Receiver.onERC1155Received.selector;
    }

    function onERC1155BatchReceived(address, address, uint256[] calldata, uint256[] calldata, bytes calldata)
        external
        pure
        returns (bytes4)
    {
        return IERC1155Receiver.onERC1155BatchReceived.selector;
    }

    function supportsInterface(bytes4 interfaceId) external view returns (bool) {
        return interfaceId == type(IERC1155Receiver).interfaceId;
    }
}

contract ReentrancyAttackProof is DiamondHelper {
    DeployedDiamond internal d;
    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal attacker = makeAddr("attacker");

    ERC1155Facet internal token;
    SupplyFacet internal supply;
    AssetManagerFacet internal am;
    AccessControlFacet internal ac;

    uint256 internal TOKEN_1;
    bytes32 internal constant ISSUER_ROLE = keccak256("ISSUER_ROLE");
    address[] internal emptyModules;

    function setUp() public {
        d = deployDiamond(owner);
        token = ERC1155Facet(address(d.diamond));
        supply = SupplyFacet(address(d.diamond));
        am = AssetManagerFacet(address(d.diamond));
        ac = AccessControlFacet(address(d.diamond));

        uint16[] memory countries = new uint16[](0);
        vm.startPrank(owner);
        TOKEN_1 = am.registerAsset(
            IAssetManager.RegisterAssetParams({
                name: "RWA Token", symbol: "RWA", uri: "", supplyCap: 10_000,
                identityProfileId: 0, complianceModules: emptyModules,
                issuer: owner, allowedCountries: countries
            })
        );
        ac.grantRole(ISSUER_ROLE, owner);
        vm.stopPrank();
    }

    /// @notice Proves that ReentrancyGuard BLOCKS the reentrancy attack.
    ///         Without the guard (vulnerable version), this test would show
    ///         Alice losing all her tokens via reentrancy.
    ///         With ReentrancyGuard active, the reentrant call reverts,
    ///         proving the fix works.
    function test_Prove_ReentrancyGuard_BlocksAttack() public {
        vm.prank(owner);
        supply.mint(TOKEN_1, alice, 1000);

        DrainingReceiver drainer = new DrainingReceiver(address(d.diamond));
        drainer.setAttack(alice, attacker, TOKEN_1);

        vm.prank(alice);
        token.setApprovalForAll(address(drainer), true);

        uint256 aliceBefore = token.balanceOf(alice, TOKEN_1);
        uint256 attackerBefore = token.balanceOf(attacker, TOKEN_1);
        uint256 drainerBefore = token.balanceOf(address(drainer), TOKEN_1);

        console.log("=== BEFORE THE ATTACK ===");
        console.log("Alice (victim):            ", aliceBefore);
        console.log("Attacker (profit):         ", attackerBefore);
        console.log("DrainingReceiver:          ", drainerBefore);

        console.log("");
        console.log(">>> Attempting reentrancy attack...");
        console.log(">>> With ReentrancyGuard active, the attack MUST revert!");

        // The transfer will succeed (200 to drainer), but the reentrant call inside
        // onERC1155Received will revert due to ReentrancyGuard.
        // The outer transfer also reverts because ERC1155Facet uses nonReentrant
        // and the callback reverts.
        vm.prank(alice);
        vm.expectRevert();
        token.safeTransferFrom(alice, address(drainer), TOKEN_1, 200, "");

        uint256 aliceAfter = token.balanceOf(alice, TOKEN_1);
        uint256 attackerAfter = token.balanceOf(attacker, TOKEN_1);
        uint256 drainerAfter = token.balanceOf(address(drainer), TOKEN_1);

        console.log("");
        console.log("=== AFTER THE ATTACK (BLOCKED) ===");
        console.log("Alice:                     ", aliceAfter);
        console.log("Attacker:                  ", attackerAfter);
        console.log("DrainingReceiver:          ", drainerAfter);

        // Since the attack reverted, no balances changed
        assertEq(aliceAfter, 1000, "Alice kept all tokens");
        assertEq(attackerAfter, 0, "Attacker gained nothing");
        assertEq(drainerAfter, 0, "DrainingReceiver received nothing");

        console.log("");
        console.log("=== ATTACK BLOCKED BY REENTRANCY GUARD ===");
        console.log("Alice sent 0, lost 0. ReentrancyGuard worked!");
    }
}
