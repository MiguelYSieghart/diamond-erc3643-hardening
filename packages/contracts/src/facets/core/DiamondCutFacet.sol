// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IDiamondCut} from "../../interfaces/core/IDiamond.sol";
import {LibDiamond} from "../../libraries/LibDiamond.sol";

/// @title DiamondCutFacet
/// @author Renan Correa <renan.correa@hubweb3.com>
/// @notice Implements EIP-2535 diamondCut with opt-in timelock.
///         Timelock is disabled by default (timelockDuration = 0).
///         The Diamond owner can enable it via setTimelockDuration().
///         When enabled (duration > 0), direct diamondCut is blocked;
///         changes must go through proposeDiamondCut + wait + executeDiamondCut.
/// @custom:security-contact renan.correa@hubweb3.com
contract DiamondCutFacet is IDiamondCut {
    error DirectCutBlockedByTimelock();
    error ProposalNotFound();
    error ProposalNotReady();
    error ProposalAlreadyExecuted();

    struct Proposal {
        FacetCut[] cuts;
        address init;
        bytes data;
        uint256 proposedAt;
        bool executed;
    }

    uint256 public timelockDuration;
    Proposal[] private _proposals;

    /// @notice Sets the timelock delay. Only callable by the Diamond owner.
    ///         Set to 0 to disable timelock (direct cuts allowed).
    ///         Set to > 0 (e.g. 7 days) to require a delay for all cuts.
    function setTimelockDuration(uint256 _duration) external {
        LibDiamond.enforceIsContractOwner();
        timelockDuration = _duration;
    }

    /// @notice Returns the number of pending+executed proposals.
    function getProposalCount() external view returns (uint256) {
        return _proposals.length;
    }

    /// @inheritdoc IDiamondCut
    function diamondCut(
        FacetCut[] calldata _diamondCut,
        address _init,
        bytes calldata _calldata
    ) external override {
        LibDiamond.enforceIsContractOwner();
        if (timelockDuration > 0) revert DirectCutBlockedByTimelock();
        LibDiamond.diamondCut(_diamondCut, _init, _calldata);
    }

    /// @notice Proposes a diamond cut for later execution.
    ///         Only callable by the Diamond owner.
    function proposeDiamondCut(FacetCut[] calldata _diamondCut, address _init, bytes calldata _calldata)
        external
    {
        LibDiamond.enforceIsContractOwner();
        _proposals.push(Proposal({
            cuts: _diamondCut,
            init: _init,
            data: _calldata,
            proposedAt: block.timestamp,
            executed: false
        }));
    }

    /// @notice Executes a previously proposed diamond cut after the timelock delay.
    ///         Only callable by the Diamond owner.
    function executeDiamondCut(uint256 proposalId) external {
        LibDiamond.enforceIsContractOwner();
        if (proposalId >= _proposals.length) revert ProposalNotFound();
        Proposal storage p = _proposals[proposalId];
        if (p.executed) revert ProposalAlreadyExecuted();
        if (block.timestamp < p.proposedAt + timelockDuration) revert ProposalNotReady();
        p.executed = true;
        LibDiamond.diamondCut(p.cuts, p.init, p.data);
    }
}
