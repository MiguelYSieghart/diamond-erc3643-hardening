// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Script, console2} from "forge-std/Script.sol";

import {Diamond} from "../src/Diamond.sol";
import {DiamondInit} from "../src/initializers/DiamondInit.sol";
import {DiamondCutFacet} from "../src/facets/core/DiamondCutFacet.sol";
import {DiamondLoupeFacet} from "../src/facets/core/DiamondLoupeFacet.sol";
import {OwnershipFacet} from "../src/facets/core/OwnershipFacet.sol";
import {AccessControlFacet} from "../src/facets/security/AccessControlFacet.sol";
import {PauseFacet} from "../src/facets/security/PauseFacet.sol";
import {EmergencyFacet} from "../src/facets/security/EmergencyFacet.sol";
import {FreezeFacet} from "../src/facets/rwa/FreezeFacet.sol";
import {RecoveryFacet} from "../src/facets/rwa/RecoveryFacet.sol";
import {SnapshotFacet} from "../src/facets/rwa/SnapshotFacet.sol";
import {DividendFacet} from "../src/facets/rwa/DividendFacet.sol";
import {AssetGroupFacet} from "../src/facets/rwa/AssetGroupFacet.sol";
import {AssetManagerFacet} from "../src/facets/token/AssetManagerFacet.sol";
import {ClaimTopicsFacet} from "../src/facets/identity/ClaimTopicsFacet.sol";
import {TrustedIssuerFacet} from "../src/facets/identity/TrustedIssuerFacet.sol";
import {IdentityRegistryFacet} from "../src/facets/identity/IdentityRegistryFacet.sol";
import {ComplianceRouterFacet} from "../src/facets/compliance/ComplianceRouterFacet.sol";
import {PluginRouterFacet} from "../src/facets/routers/PluginRouterFacet.sol";
import {GlobalPluginFacet} from "../src/facets/plugins/GlobalPluginFacet.sol";
import {ERC1155Facet} from "../src/facets/token/ERC1155Facet.sol";
import {SupplyFacet} from "../src/facets/token/SupplyFacet.sol";
import {MetadataFacet} from "../src/facets/token/MetadataFacet.sol";
import {IDiamond, IDiamondCut, IDiamondLoupe} from "../src/interfaces/core/IDiamond.sol";
// solhint-disable-next-line import-path-check
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";
import {IERC1155MetadataURI} from "@openzeppelin/contracts/token/ERC1155/extensions/IERC1155MetadataURI.sol";

/// @dev Sets EIP-1967 implementation slot so Polygonscan shows "Read/Write as Proxy".
contract EIP1967Init {
    bytes32 internal constant _IMPLEMENTATION_SLOT =
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc;

    function init(address implementation) external {
        assembly {
            sstore(_IMPLEMENTATION_SLOT, implementation)
        }
    }
}

/// @title Deploy
/// @author Renan Correa <renan.correa@hubweb3.com>
/// @notice Deploys the Diamond proxy with all facets and initializes ERC-165 interfaces.
///
/// Usage (local):
///   anvil &
///   forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast -vvvv
///
/// Usage (production — never use plain --private-key):
///   cast wallet import deployer --interactive
///   forge script script/Deploy.s.sol --rpc-url $RPC_URL --account deployer --broadcast -vvvv
///
/// Environment:
///   OWNER_ADDRESS — Diamond owner (defaults to msg.sender)
contract Deploy is Script {
    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    error Deploy__UnexpectedFacetCount(uint256 expected, uint256 actual);
    error Deploy__WrongOwner(address expected, address actual);
    error Deploy__MissingInterface(bytes4 interfaceId);
    function run() external {
        address owner = vm.envOr("OWNER_ADDRESS", msg.sender);

        vm.startBroadcast();

        // ── 1. Deploy facets ────────────────────────────────────────

        DiamondCutFacet cutFacet = new DiamondCutFacet();
        DiamondLoupeFacet loupeFacet = new DiamondLoupeFacet();
        OwnershipFacet ownershipFacet = new OwnershipFacet();
        AccessControlFacet accessControlFacet = new AccessControlFacet();
        PauseFacet pauseFacet = new PauseFacet();
        EmergencyFacet emergencyFacet = new EmergencyFacet();
        FreezeFacet freezeFacet = new FreezeFacet();
        RecoveryFacet recoveryFacet = new RecoveryFacet();
        AssetManagerFacet assetManagerFacet = new AssetManagerFacet();
        ClaimTopicsFacet claimTopicsFacet = new ClaimTopicsFacet();
        TrustedIssuerFacet trustedIssuerFacet = new TrustedIssuerFacet();
        IdentityRegistryFacet identityRegistryFacet = new IdentityRegistryFacet();
        ComplianceRouterFacet complianceRouterFacet = new ComplianceRouterFacet();
        ERC1155Facet erc1155Facet = new ERC1155Facet();
        SupplyFacet supplyFacet = new SupplyFacet();
        MetadataFacet metadataFacet = new MetadataFacet();
        SnapshotFacet snapshotFacet = new SnapshotFacet();
        DividendFacet dividendFacet = new DividendFacet();
        AssetGroupFacet assetGroupFacet = new AssetGroupFacet();
        PluginRouterFacet pluginRouterFacet = new PluginRouterFacet();
        GlobalPluginFacet globalPluginFacet = new GlobalPluginFacet();
        DiamondInit diamondInit = new DiamondInit();

        // ── 2. Deploy Diamond ───────────────────────────────────────

        Diamond diamond = new Diamond(owner, address(cutFacet));

        // ── 3. Build facet cuts ─────────────────────────────────────

        IDiamond.FacetCut[] memory cuts = new IDiamond.FacetCut[](21);

        cuts[0] = _cut(address(loupeFacet), _loupeSelectors());
        cuts[1] = _cut(address(ownershipFacet), _ownershipSelectors());
        cuts[2] = _cut(address(accessControlFacet), _accessControlSelectors());
        cuts[3] = _cut(address(pauseFacet), _pauseSelectors());
        cuts[4] = _cut(address(emergencyFacet), _emergencySelectors());
        cuts[5] = _cut(address(freezeFacet), _freezeSelectors());
        cuts[6] = _cut(address(recoveryFacet), _recoverySelectors());
        cuts[7] = _cut(address(assetManagerFacet), _assetManagerSelectors());
        cuts[8] = _cut(address(claimTopicsFacet), _claimTopicsSelectors());
        cuts[9] = _cut(address(trustedIssuerFacet), _trustedIssuerSelectors());
        cuts[10] = _cut(address(identityRegistryFacet), _identityRegistrySelectors());
        cuts[11] = _cut(address(complianceRouterFacet), _complianceRouterSelectors());
        cuts[12] = _cut(address(erc1155Facet), _erc1155Selectors());
        cuts[13] = _cut(address(supplyFacet), _supplySelectors());
        cuts[14] = _cut(address(metadataFacet), _metadataSelectors());
        cuts[15] = _cut(address(snapshotFacet), _snapshotSelectors());
        cuts[16] = _cut(address(dividendFacet), _dividendSelectors());
        cuts[17] = _cut(address(assetGroupFacet), _assetGroupSelectors());
        cuts[18] = _cut(address(pluginRouterFacet), _pluginRouterSelectors());
        cuts[19] = _cut(address(globalPluginFacet), _globalPluginSelectors());
        // Mesmo address(cutFacet) já registrado pelo construtor do Diamond com diamondCut:
        // este segundo cut apenas acrescenta os selectors de timelock àquele facet já existente,
        // portanto facetAddresses() continua 21 (invariante verificada em _verify).
        cuts[20] = _cut(address(cutFacet), _diamondCutTimelockSelectors());

        // ── 4. Execute diamond cut + init ───────────────────────────

        string memory tokenName = vm.envOr("TOKEN_NAME", string("Diamond RWA"));
        string memory tokenSymbol = vm.envOr("TOKEN_SYMBOL", string("dRWA"));

        IDiamondCut(address(diamond)).diamondCut(
            cuts, address(diamondInit), abi.encodeCall(DiamondInit.init, (tokenName, tokenSymbol))
        );

        // ── 5. Set EIP-1967 implementation slot for Polygonscan proxy detection ──

        EIP1967Init eip1967Init = new EIP1967Init();
        IDiamondCut(address(diamond)).diamondCut(
            new IDiamond.FacetCut[](0),
            address(eip1967Init),
            abi.encodeCall(EIP1967Init.init, (address(loupeFacet)))
        );

        // ── 5b. Timelock (opt-in) ───────────────────────────────────
        // O timelock nasce desligado (timelockDuration = 0). Para ativá-lo já no deploy:
        //   TIMELOCK_DURATION=604800 make deploy-local   (7 dias, em segundos)
        // A partir daí diamondCut direto reverte com DirectCutBlockedByTimelock() e
        // mudanças passam por proposeDiamondCut + espera + executeDiamondCut.
        uint256 timelockDuration = vm.envOr("TIMELOCK_DURATION", uint256(0));
        if (timelockDuration > 0) {
            DiamondCutFacet(address(diamond)).setTimelockDuration(timelockDuration);
        }

        vm.stopBroadcast();

        // ── 6. Log addresses ────────────────────────────────────────

        console2.log("");
        console2.log("=== Diamond ERC-3643 Protocol ===");
        console2.log("");
        console2.log("Diamond              :", address(diamond));
        console2.log("Owner                :", owner);
        console2.log("Timelock (s)         :", timelockDuration);
        console2.log("");
        console2.log("--- Core ---");
        console2.log("DiamondCutFacet      :", address(cutFacet));
        console2.log("DiamondLoupeFacet    :", address(loupeFacet));
        console2.log("OwnershipFacet       :", address(ownershipFacet));
        console2.log("");
        console2.log("--- Security ---");
        console2.log("AccessControlFacet   :", address(accessControlFacet));
        console2.log("PauseFacet           :", address(pauseFacet));
        console2.log("EmergencyFacet       :", address(emergencyFacet));
        console2.log("");
        console2.log("--- RWA ---");
        console2.log("FreezeFacet          :", address(freezeFacet));
        console2.log("RecoveryFacet        :", address(recoveryFacet));
        console2.log("SnapshotFacet        :", address(snapshotFacet));
        console2.log("DividendFacet        :", address(dividendFacet));
        console2.log("AssetGroupFacet      :", address(assetGroupFacet));
        console2.log("");
        console2.log("--- Token ---");
        console2.log("AssetManagerFacet    :", address(assetManagerFacet));
        console2.log("ERC1155Facet         :", address(erc1155Facet));
        console2.log("SupplyFacet          :", address(supplyFacet));
        console2.log("MetadataFacet        :", address(metadataFacet));
        console2.log("");
        console2.log("--- Identity ---");
        console2.log("ClaimTopicsFacet     :", address(claimTopicsFacet));
        console2.log("TrustedIssuerFacet   :", address(trustedIssuerFacet));
        console2.log("IdentityRegistryFacet:", address(identityRegistryFacet));
        console2.log("");
        console2.log("--- Compliance ---");
        console2.log("ComplianceRouterFacet:", address(complianceRouterFacet));
        console2.log("");
        console2.log("--- Plugins ---");
        console2.log("PluginRouterFacet    :", address(pluginRouterFacet));
        console2.log("GlobalPluginFacet    :", address(globalPluginFacet));
        console2.log("");
        console2.log("--- Initializers ---");
        console2.log("DiamondInit          :", address(diamondInit));
        console2.log("EIP1967Init          :", address(eip1967Init));
        console2.log("");

        // ── 7. Verify ───────────────────────────────────────────────

        _verify(diamond, owner);
    }

    /*//////////////////////////////////////////////////////////////
                            HELPERS
    //////////////////////////////////////////////////////////////*/

    function _cut(address facet, bytes4[] memory selectors)
        internal
        pure
        returns (IDiamond.FacetCut memory)
    {
        return IDiamond.FacetCut({
            facetAddress: facet,
            action: IDiamond.FacetCutAction.Add,
            functionSelectors: selectors
        });
    }

    /*//////////////////////////////////////////////////////////////
                        SELECTOR BUILDERS
    //////////////////////////////////////////////////////////////*/

    function _loupeSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](5);
        sels[0] = IDiamondLoupe.facets.selector;
        sels[1] = IDiamondLoupe.facetFunctionSelectors.selector;
        sels[2] = IDiamondLoupe.facetAddresses.selector;
        sels[3] = IDiamondLoupe.facetAddress.selector;
        sels[4] = IERC165.supportsInterface.selector;
    }

    function _ownershipSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](4);
        sels[0] = OwnershipFacet.transferOwnership.selector;
        sels[1] = OwnershipFacet.acceptOwnership.selector;
        sels[2] = OwnershipFacet.owner.selector;
        sels[3] = OwnershipFacet.pendingOwner.selector;
    }

    function _accessControlSelectors() internal pure returns (bytes4[] memory sels) {
        // 6 globais + 5 token-scoped (hardening). Os token-scoped existem na fonte
        // (AccessControlFacet) mas, sem este registro, ficam inalcançáveis num deploy
        // real: só o owner conseguiria mintar (SupplyFacet exige papel token-scoped).
        sels = new bytes4[](11);
        sels[0] = AccessControlFacet.grantRole.selector;
        sels[1] = AccessControlFacet.revokeRole.selector;
        sels[2] = AccessControlFacet.renounceRole.selector;
        sels[3] = AccessControlFacet.setRoleAdmin.selector;
        sels[4] = AccessControlFacet.hasRole.selector;
        sels[5] = AccessControlFacet.getRoleAdmin.selector;
        sels[6] = AccessControlFacet.grantTokenRole.selector;
        sels[7] = AccessControlFacet.revokeTokenRole.selector;
        sels[8] = AccessControlFacet.renounceTokenRole.selector;
        sels[9] = AccessControlFacet.hasTokenRole.selector;
        sels[10] = AccessControlFacet.hasRoleWithToken.selector;
    }

    function _diamondCutTimelockSelectors() internal pure returns (bytes4[] memory sels) {
        // Selectors de timelock do cutFacet (mesma address já registrada no construtor com
        // diamondCut). Sem este registro o timelock fica morto: setTimelockDuration() e o fluxo
        // propose/execute nunca seriam chamáveis num deploy real. NOTA: diamondCut.selector NÃO
        // entra aqui — ele já foi registrado pelo construtor do Diamond.
        sels = new bytes4[](5);
        sels[0] = DiamondCutFacet.setTimelockDuration.selector;
        sels[1] = DiamondCutFacet.getProposalCount.selector;
        sels[2] = DiamondCutFacet.proposeDiamondCut.selector;
        sels[3] = DiamondCutFacet.executeDiamondCut.selector;
        // Getter auto-gerado de state var public nao expoe `.selector` via tipo do contrato:
        // usar o literal bytes4(keccak256("timelockDuration()")) == 0x2bbca157.
        sels[4] = bytes4(keccak256("timelockDuration()"));
    }

    function _pauseSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](6);
        sels[0] = PauseFacet.pauseProtocol.selector;
        sels[1] = PauseFacet.unpauseProtocol.selector;
        sels[2] = PauseFacet.pauseAsset.selector;
        sels[3] = PauseFacet.unpauseAsset.selector;
        sels[4] = PauseFacet.isProtocolPaused.selector;
        sels[5] = PauseFacet.isAssetPaused.selector;
    }

    function _emergencySelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](2);
        sels[0] = EmergencyFacet.emergencyPause.selector;
        sels[1] = EmergencyFacet.isEmergencyPaused.selector;
    }

    function _freezeSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](8);
        sels[0] = FreezeFacet.setWalletFrozen.selector;
        sels[1] = FreezeFacet.setAssetWalletFrozen.selector;
        sels[2] = FreezeFacet.setFrozenAmount.selector;
        sels[3] = FreezeFacet.setLockupExpiry.selector;
        sels[4] = FreezeFacet.isWalletFrozen.selector;
        sels[5] = FreezeFacet.isAssetWalletFrozen.selector;
        sels[6] = FreezeFacet.getFrozenAmount.selector;
        sels[7] = FreezeFacet.getLockupExpiry.selector;
    }

    function _recoverySelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](1);
        sels[0] = RecoveryFacet.recoverWallet.selector;
    }

    function _assetManagerSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](18);
        sels[0] = AssetManagerFacet.registerAsset.selector;
        sels[1] = AssetManagerFacet.addComplianceModule.selector;
        sels[2] = AssetManagerFacet.removeComplianceModule.selector;
        sels[3] = AssetManagerFacet.setComplianceModules.selector;
        sels[4] = AssetManagerFacet.setIdentityProfile.selector;
        sels[5] = AssetManagerFacet.setIssuer.selector;
        sels[6] = AssetManagerFacet.setSupplyCap.selector;
        sels[7] = AssetManagerFacet.setAllowedCountries.selector;
        sels[8] = AssetManagerFacet.setAssetUri.selector;
        sels[9] = AssetManagerFacet.getAssetConfig.selector;
        sels[10] = AssetManagerFacet.getComplianceModules.selector;
        sels[11] = AssetManagerFacet.getRegisteredTokenIds.selector;
        sels[12] = AssetManagerFacet.assetExists.selector;
        sels[13] = AssetManagerFacet.nextTokenId.selector;
        sels[14] = AssetManagerFacet.addPluginModule.selector;
        sels[15] = AssetManagerFacet.removePluginModule.selector;
        sels[16] = AssetManagerFacet.setPluginModules.selector;
        sels[17] = AssetManagerFacet.getPluginModules.selector;
    }

    function _claimTopicsSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](5);
        sels[0] = ClaimTopicsFacet.createProfile.selector;
        sels[1] = ClaimTopicsFacet.setProfileClaimTopics.selector;
        sels[2] = ClaimTopicsFacet.getProfileClaimTopics.selector;
        sels[3] = ClaimTopicsFacet.getProfileVersion.selector;
        sels[4] = ClaimTopicsFacet.profileExists.selector;
    }

    function _trustedIssuerSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](3);
        sels[0] = TrustedIssuerFacet.addTrustedIssuer.selector;
        sels[1] = TrustedIssuerFacet.removeTrustedIssuer.selector;
        sels[2] = TrustedIssuerFacet.isTrustedIssuer.selector;
    }

    function _identityRegistrySelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](9);
        sels[0] = IdentityRegistryFacet.registerIdentity.selector;
        sels[1] = IdentityRegistryFacet.deleteIdentity.selector;
        sels[2] = IdentityRegistryFacet.updateIdentity.selector;
        sels[3] = IdentityRegistryFacet.updateCountry.selector;
        sels[4] = IdentityRegistryFacet.batchRegisterIdentity.selector;
        sels[5] = IdentityRegistryFacet.isVerified.selector;
        sels[6] = IdentityRegistryFacet.getIdentity.selector;
        sels[7] = IdentityRegistryFacet.getCountry.selector;
        sels[8] = IdentityRegistryFacet.contains.selector;
    }

    function _complianceRouterSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](4);
        sels[0] = ComplianceRouterFacet.canTransfer.selector;
        sels[1] = ComplianceRouterFacet.transferred.selector;
        sels[2] = ComplianceRouterFacet.minted.selector;
        sels[3] = ComplianceRouterFacet.burned.selector;
    }

    function _pluginRouterSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](1);
        sels[0] = PluginRouterFacet.pluginAction.selector;
    }

    function _globalPluginSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](8);
        sels[0] = GlobalPluginFacet.registerGlobalPlugin.selector;
        sels[1] = GlobalPluginFacet.removeGlobalPlugin.selector;
        sels[2] = GlobalPluginFacet.setGlobalPluginStatus.selector;
        sels[3] = GlobalPluginFacet.getGlobalPlugins.selector;
        sels[4] = GlobalPluginFacet.getActiveGlobalPlugins.selector;
        sels[5] = GlobalPluginFacet.getGlobalPluginInfo.selector;
        sels[6] = GlobalPluginFacet.isGlobalPlugin.selector;
        sels[7] = GlobalPluginFacet.globalPluginCount.selector;
    }

    function _erc1155Selectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](7);
        sels[0] = ERC1155Facet.safeTransferFrom.selector;
        sels[1] = ERC1155Facet.safeBatchTransferFrom.selector;
        sels[2] = ERC1155Facet.setApprovalForAll.selector;
        sels[3] = ERC1155Facet.balanceOf.selector;
        sels[4] = ERC1155Facet.balanceOfBatch.selector;
        sels[5] = ERC1155Facet.isApprovedForAll.selector;
        sels[6] = ERC1155Facet.partitionBalanceOf.selector;
    }

    function _supplySelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](7);
        sels[0] = SupplyFacet.mint.selector;
        sels[1] = SupplyFacet.batchMint.selector;
        sels[2] = SupplyFacet.burn.selector;
        sels[3] = SupplyFacet.forcedTransfer.selector;
        sels[4] = SupplyFacet.totalSupply.selector;
        sels[5] = SupplyFacet.holderCount.selector;
        sels[6] = SupplyFacet.isHolder.selector;
    }

    function _metadataSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](9);
        sels[0] = MetadataFacet.uri.selector;
        sels[1] = bytes4(0x00ad800c); // name(uint256)
        sels[2] = bytes4(0x4e41a1fb); // symbol(uint256)
        sels[3] = MetadataFacet.supplyCap.selector;
        sels[4] = MetadataFacet.issuer.selector;
        sels[5] = MetadataFacet.allowedCountries.selector;
        sels[6] = MetadataFacet.tokenInfo.selector;
        sels[7] = bytes4(0x06fdde03); // name()
        sels[8] = bytes4(0x95d89b41); // symbol()
    }

    function _snapshotSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](8);
        sels[0] = SnapshotFacet.createSnapshot.selector;
        sels[1] = SnapshotFacet.recordHolder.selector;
        sels[2] = SnapshotFacet.recordHoldersBatch.selector;
        sels[3] = SnapshotFacet.getSnapshot.selector;
        sels[4] = SnapshotFacet.getSnapshotBalance.selector;
        sels[5] = SnapshotFacet.getTokenSnapshots.selector;
        sels[6] = SnapshotFacet.getLatestSnapshotId.selector;
        sels[7] = SnapshotFacet.nextSnapshotId.selector;
    }

    function _dividendSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](6);
        sels[0] = DividendFacet.createDividend.selector;
        sels[1] = DividendFacet.claimDividend.selector;
        sels[2] = DividendFacet.getDividend.selector;
        sels[3] = DividendFacet.hasClaimed.selector;
        sels[4] = DividendFacet.claimableAmount.selector;
        sels[5] = DividendFacet.getTokenDividends.selector;
    }

    function _assetGroupSelectors() internal pure returns (bytes4[] memory sels) {
        sels = new bytes4[](8);
        sels[0] = AssetGroupFacet.createGroup.selector;
        sels[1] = AssetGroupFacet.mintUnit.selector;
        sels[2] = AssetGroupFacet.mintUnitBatch.selector;
        sels[3] = AssetGroupFacet.getGroup.selector;
        sels[4] = AssetGroupFacet.getGroupChildren.selector;
        sels[5] = AssetGroupFacet.getChildGroup.selector;
        sels[6] = AssetGroupFacet.getRegisteredGroupIds.selector;
        sels[7] = AssetGroupFacet.groupExists.selector;
    }

    /*//////////////////////////////////////////////////////////////
                        POST-DEPLOY VERIFICATION
    //////////////////////////////////////////////////////////////*/

    function _verify(Diamond diamond, address expectedOwner) internal view {
        // Facet count
        address[] memory facetAddrs = IDiamondLoupe(address(diamond)).facetAddresses();
        if (facetAddrs.length != 21) {
            revert Deploy__UnexpectedFacetCount(21, facetAddrs.length);
        }

        // Ownership
        address actualOwner = OwnershipFacet(address(diamond)).owner();
        if (actualOwner != expectedOwner) {
            revert Deploy__WrongOwner(expectedOwner, actualOwner);
        }

        // Required ERC-165 interfaces
        IERC165 erc165 = IERC165(address(diamond));

        bytes4[5] memory requiredInterfaces = [
            type(IERC165).interfaceId,
            type(IDiamondCut).interfaceId,
            type(IDiamondLoupe).interfaceId,
            type(IERC1155).interfaceId,
            type(IERC1155MetadataURI).interfaceId
        ];

        for (uint256 i; i < requiredInterfaces.length; ++i) {
            if (!erc165.supportsInterface(requiredInterfaces[i])) {
                revert Deploy__MissingInterface(requiredInterfaces[i]);
            }
        }

        console2.log("=== Verification OK ===");
        console2.log("Facets registered    :", facetAddrs.length);
    }
}
