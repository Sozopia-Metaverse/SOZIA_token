// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

contract SOZIAToken is ERC20, ERC20Burnable, ReentrancyGuard, Pausable {

    uint256 public constant PRESALE = 200_000_000 * 1e18;
    uint256 public constant COMMUNITY = 250_000_000 * 1e18;
    uint256 public constant STAKING = 150_000_000 * 1e18;
    uint256 public constant TEAM = 100_000_000 * 1e18;
    uint256 public constant LIQUIDITY = 100_000_000 * 1e18;
    uint256 public constant MARKETING = 70_000_000 * 1e18;
    uint256 public constant ADVISOR = 50_000_000 * 1e18;
    uint256 public constant DONATION = 50_000_000 * 1e18;
    uint256 public constant TREASURY = 30_000_000 * 1e18;
    uint256 public constant TOTAL_SUPPLY_CAP = TEAM + ADVISOR + COMMUNITY + PRESALE + STAKING + LIQUIDITY + MARKETING + DONATION + TREASURY;

    uint256 public constant TGE_TIMESTAMP = 1706698800;
    uint256 public constant RELEASE_PERIOD_PRESALE      = 365 days;
    uint256 public constant TGE_UNLOCKED_PRESALE        = 20;
    uint256 public constant LOCK_PERIOD_COMMUNITY       = 3 * 30 days;
    uint256 public constant RELEASE_PERIOD_COMMUNITY    = 2 * 365 days;
    uint256 public constant LOCK_PERIOD_STAKING         = 365 days;
    uint256 public constant RELEASE_PERIOD_STAKING      = 4 * 365 days;
    uint256 public constant LOCK_PERIOD_TEAM            = 365 days;
    uint256 public constant RELEASE_PERIOD_TEAM         = 3 * 365 days;
    uint256 public constant RELEASE_PERIOD_LIQUIDITY    = 3 * 365 days;
    uint256 public constant TGE_UNLOCKED_LIQUIDITY      = 20;
    uint256 public constant RELEASE_PERIOD_MARKETTING   = 18 * 30 days;
    uint256 public constant TGE_UNLOCKED_MARKETTING     = 10;
    uint256 public constant LOCK_PERIOD_ADVISOR         = 6 * 30 days;
    uint256 public constant RELEASE_PERIOD_ADVISOR      = 18 * 30 days;
    uint256 public constant LOCK_PERIOD_DONATION        = 3 * 30 days;
    uint256 public constant RELEASE_PERIOD_DONATION     = 3 * 365 days;
    uint256 public constant LOCK_PERIOD_TREASURY        = 6 * 30 days;
    uint256 public constant RELEASE_PERIOD_TREASURY     = 365 days;

    enum TokenBucket { COMPANY, COMMUNITY, STAKING, TEAM, LIQUIDITY, MARKETING, ADVISOR, DONATION, TREASURY }

    struct VestingInfo {
        uint256 total;
        uint256 initialUnlockPct;
        uint256 lockEnd;
        uint256 releasePeriod;
        uint256 claimed;
        uint256 reserved;
        address wallet;
    }

    mapping(TokenBucket => VestingInfo) private _vesting;

    address[] public operators;
    mapping(address => bool) public isOperator;
    uint256 public approvalThreshold;

    struct Proposal {
        TokenBucket bucket;
        uint256 amount;
        address wallet;
        uint256 approvals;
        mapping(address => bool) approvedBy;
        bool executed;
        address proposer;
    }

    mapping(uint256 => Proposal) private _proposals;
    uint256 private _nextProposalId = 1;

    mapping(TokenBucket => uint256) public pendingProposalForBucket;

    error NoTokensToClaim();
    error ZeroAddress();
    error TotalSupplyExceeded();
    error NotOperator();
    error InvalidThreshold();
    error DuplicateOperator();
    error ContractPaused();
    error AlreadyApproved();
    error AlreadyExecuted();
    error NotProposer();
    error CannotCancelAfterApprovals();
    error ActiveProposalExists(TokenBucket bucket);

    event Claimed(TokenBucket indexed bucket, address indexed wallet, uint256 amount);
    event ProposalCreated(uint256 indexed proposalId, TokenBucket bucket, uint256 amount, address proposer);
    event ProposalApproved(uint256 indexed proposalId, address indexed operator);
    event ProposalExecuted(uint256 indexed proposalId, address executor);
    event ProposalCanceled(uint256 indexed proposalId, address canceledBy);
    event OperatorAdded(address indexed op);
    event ApprovalThresholdChanged(uint256 newThreshold);

    constructor(
        address _companyWallet,
        address _teamWallet,
        address _advisoryWallet,
        address _communityWallet,
        address _stakingWallet,
        address[] memory _initialOperators,
        uint256 _initialThreshold
    ) ERC20("SOZIA Token", "SOZIA") {
        if (_companyWallet == address(0) || _teamWallet == address(0) || _advisoryWallet == address(0) || _communityWallet == address(0) || _stakingWallet == address(0)) revert ZeroAddress();
        if (_initialThreshold == 0 || _initialThreshold > _initialOperators.length) revert InvalidThreshold();

        _vesting[TokenBucket.COMPANY] = VestingInfo
        (
            PRESALE, TGE_UNLOCKED_PRESALE, TGE_TIMESTAMP, 1, 0, 0, _companyWallet
        );
        _vesting[TokenBucket.COMMUNITY] = VestingInfo(
            COMMUNITY, 0, TGE_TIMESTAMP + LOCK_PERIOD_COMMUNITY, RELEASE_PERIOD_COMMUNITY, 0, 0, _communityWallet
        );
        _vesting[TokenBucket.STAKING] = VestingInfo(
            STAKING, 0, TGE_TIMESTAMP + LOCK_PERIOD_STAKING, RELEASE_PERIOD_COMMUNITY, 0, 0, _stakingWallet
        );
        _vesting[TokenBucket.TEAM] = VestingInfo(
            TEAM, 0, TGE_TIMESTAMP + LOCK_PERIOD_TEAM, RELEASE_PERIOD_TEAM, 0, 0, _teamWallet
        );
        _vesting[TokenBucket.LIQUIDITY] = VestingInfo(
            LIQUIDITY, 0, TGE_TIMESTAMP + LOCK_PERIOD_TEAM, 1, 0, 0, _stakingWallet
        );
        _vesting[TokenBucket.MARKETING] = VestingInfo(
            MARKETING, TGE_UNLOCKED_MARKETTING, TGE_TIMESTAMP, 1, 0, 0, _companyWallet
        );
        _vesting[TokenBucket.ADVISOR] = VestingInfo(
            ADVISOR, 0, TGE_TIMESTAMP + LOCK_PERIOD_ADVISOR, RELEASE_PERIOD_ADVISOR, 0, 0, _advisoryWallet
        );
        _vesting[TokenBucket.DONATION] = VestingInfo(
            DONATION, 0, TGE_TIMESTAMP + LOCK_PERIOD_DONATION, RELEASE_PERIOD_DONATION, 0, 0, _communityWallet
        );
        _vesting[TokenBucket.TREASURY] = VestingInfo(
            TREASURY, 0, TGE_TIMESTAMP + LOCK_PERIOD_TREASURY, RELEASE_PERIOD_TREASURY, 0, 0, _communityWallet
        );

        for (uint256 i = 0; i < _initialOperators.length; i++) {
            address op = _initialOperators[i];
            if (op == address(0)) revert ZeroAddress();
            if (isOperator[op]) revert DuplicateOperator();
            operators.push(op);
            isOperator[op] = true;
            emit OperatorAdded(op);
        }
        approvalThreshold = _initialThreshold;
        emit ApprovalThresholdChanged(_initialThreshold);
    }

    modifier onlyOperator() {
        if (!isOperator[msg.sender]) revert NotOperator();
        _;
    }

    modifier whenNotPausedOrOperator() {
        if (paused() && !isOperator[msg.sender]) revert ContractPaused();
        _;
    }

    function _linearUnlocked(VestingInfo memory v) internal view returns (uint256) {
        uint256 unlocked = (v.total * v.initialUnlockPct) / 100;

        if (block.timestamp > v.lockEnd) {
            uint256 elapsed = block.timestamp - v.lockEnd;
            uint256 vestable = v.total - unlocked;

            if (elapsed >= v.releasePeriod) {
                unlocked += vestable;
            } else {
                unlocked += (vestable * elapsed) / v.releasePeriod;
            }
        }
        return unlocked;
    }

    function _claimable(TokenBucket bucket) internal view returns (uint256) {
        VestingInfo memory v = _vesting[bucket];
        uint256 unlocked = _linearUnlocked(v);
        uint256 claimedAndReserved = v.claimed + v.reserved;
        return unlocked > claimedAndReserved ? unlocked - claimedAndReserved : 0;
    }

    function claimable(TokenBucket bucket) external view returns (uint256) {
        return _claimable(bucket);
    }

    function lockedBalance(TokenBucket bucket) external view returns (uint256) {
        VestingInfo memory v = _vesting[bucket];
        uint256 unlocked = _linearUnlocked(v);
        return v.total > unlocked ? v.total - unlocked : 0;
    }

    function proposeClaimBucket(TokenBucket bucket) external onlyOperator whenNotPausedOrOperator returns (uint256) {
        uint256 amt = _claimable(bucket);
        if (amt == 0) revert NoTokensToClaim();
        if (pendingProposalForBucket[bucket] != 0) revert ActiveProposalExists(bucket);

        VestingInfo storage v = _vesting[bucket];
        v.reserved += amt;

        uint256 proposalId = _nextProposalId++;
        Proposal storage p = _proposals[proposalId];
        p.executed = false;
        p.approvals = 0;
        p.bucket = bucket;
        p.amount = amt;
        p.wallet = v.wallet;
        p.proposer = msg.sender;

        pendingProposalForBucket[bucket] = proposalId;

        emit ProposalCreated(proposalId, bucket, amt, msg.sender);
        return proposalId;
    }

    function approveProposal(uint256 proposalId) external onlyOperator nonReentrant whenNotPausedOrOperator {
        Proposal storage p = _proposals[proposalId];
        if (p.executed) revert AlreadyExecuted();
        if (p.approvedBy[msg.sender]) revert AlreadyApproved();

        p.approvedBy[msg.sender] = true;
        p.approvals++;

        emit ProposalApproved(proposalId, msg.sender);

        if (p.approvals >= approvalThreshold) {
            _executeProposal(proposalId, msg.sender);
        }
    }

    function _executeProposal(uint256 proposalId, address executor) internal {
        Proposal storage p = _proposals[proposalId];
        if (p.executed) revert AlreadyExecuted();
        p.executed = true;

        uint256 amt = p.amount;
        if (amt > 0) {
            VestingInfo storage v = _vesting[p.bucket];

            if (v.reserved < amt) revert TotalSupplyExceeded();
            v.reserved -= amt;
            v.claimed += amt;

            if (totalSupply() + amt > TOTAL_SUPPLY_CAP) revert TotalSupplyExceeded();
            _mint(p.wallet, amt);
            emit Claimed(p.bucket, p.wallet, amt);
        }

        if (pendingProposalForBucket[p.bucket] == proposalId) {
            pendingProposalForBucket[p.bucket] = 0;
        }

        emit ProposalExecuted(proposalId, executor);
    }

    function cancelProposal(uint256 proposalId) external onlyOperator nonReentrant whenNotPausedOrOperator {
        Proposal storage p = _proposals[proposalId];
        if (p.executed) revert AlreadyExecuted();
        if (p.approvals > 0) revert CannotCancelAfterApprovals();
        if (msg.sender != p.proposer) revert NotProposer();

        p.executed = true;

        VestingInfo storage v = _vesting[p.bucket];
        if (v.reserved >= p.amount) {
            v.reserved -= p.amount;
        }

        if (pendingProposalForBucket[p.bucket] == proposalId) {
            pendingProposalForBucket[p.bucket] = 0;
        }

        emit ProposalCanceled(proposalId, msg.sender);
    }

    function pause() external onlyOperator {
        _pause();
    }

    function unpause() external onlyOperator {
        _unpause();
    }

    function getProposalSummary(uint256 proposalId) external view returns (
        TokenBucket bucket,
        uint256 amount,
        address wallet,
        uint256 approvals,
        bool executed,
        address proposer
    ) {
        Proposal storage p = _proposals[proposalId];
        return (p.bucket, p.amount, p.wallet, p.approvals, p.executed, p.proposer);
    }

    function isApprovedBy(uint256 proposalId, address operator) external view returns (bool) {
        Proposal storage p = _proposals[proposalId];
        return p.approvedBy[operator];
    }

    function getOperators() external view returns (address[] memory) {
        return operators;
    }

    function getPendingProposals() external view returns (uint256[] memory) {
        uint256 count = 0;
        for (uint256 i = 1; i < _nextProposalId; i++) {
            if (!_proposals[i].executed) count++;
        }
        uint256[] memory pendingIds = new uint256[](count);
        uint256 index = 0;
        for (uint256 i = 1; i < _nextProposalId; i++) {
            if (!_proposals[i].executed) pendingIds[index++] = i;
        }
        return pendingIds;
    }

    function totalSupplyCap() external pure returns (uint256) {
        return TOTAL_SUPPLY_CAP;
    }
}