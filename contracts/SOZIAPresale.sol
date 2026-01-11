// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";

interface AggregatorV3Interface {
    function latestRoundData()
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        );
}

contract TokenPresale is
    Initializable,
    OwnableUpgradeable,
    ReentrancyGuardUpgradeable,
    PausableUpgradeable
{

    ERC20Upgradeable public token;
    address payable private treasury;
    AggregatorV3Interface public ethDataFeed;
    uint256 public minPurchase;
    uint256 public maxPurchase;
    bool public presaleEnded;
    bool public claimReleased;

    mapping(address => bool) public whitelistedTokens;

    uint256 public vestingStartTime; // Timestamp when vesting starts
    uint256 public vestingDuration; // Duration of the vesting period
    uint256 public cliffDuration; // Cliff duration before vesting starts
    uint256 public vestingPercentage; // Percentage of tokens being vested

    struct User {
        uint256 usdInvested; // Usd Invested by user
        uint256 tokensAllocated; // Total tokens allocated to user
        uint256 tokensClaimed; // Total tokens Claimed by the user
    }

    mapping(address => User) public users;

    mapping(address => mapping(address => uint256)) public contributions;

    struct Stage {
        uint256 tokensAllocated;
        uint256 tokensSold;
        uint256 rate;
        uint256 startTime;
        uint256 endTime;
        uint256 amountRaised;
        bool isActive;
    }

    uint256 public currentStageId; // Returns the ongoing stage ID

    mapping(uint256 => Stage) public stages;

    modifier onlyDuringPresale() {
        require(presaleEnded != true, "Presale not active");
        _;
    }

    modifier onlyWhenStageActive() {
        require(
            stages[currentStageId].isActive == true,
            "Current Stage not active"
        );
        _;
    }

    modifier onlyWhitelistedOrEther(address tokenAddress) {
        require(
            tokenAddress == address(0) || whitelistedTokens[tokenAddress],
            "Token not whitelisted"
        );
        _;
    }

    function initialize(
        uint256 _minPurchase,
        uint256 _maxPurchase,
        uint256 _vestingDuration,
        uint256 _cliffDuration,
        address payable _treasury,
        uint256 _referrerBonusPercentage,
        address _ethPriceFeed,
        uint256 _vestingPercentage
    ) public initializer {
        __Ownable_init();
        __ReentrancyGuard_init();
        __Pausable_init();

        minPurchase = _minPurchase;
        maxPurchase = _maxPurchase;
        vestingDuration = _vestingDuration;
        cliffDuration = _cliffDuration;
        treasury = _treasury;
        referrerBonusPercentage = _referrerBonusPercentage;
        ethDataFeed = AggregatorV3Interface(_ethPriceFeed);
        vestingPercentage = _vestingPercentage;
    }

    function initNextPresaleStage(
        uint256 tokenAllocation,
        uint256 rate
    ) external onlyOwner onlyDuringPresale {
        require(tokenAllocation > 0, "Token allocation must be greater than 0");
        require(rate > 0, "Rate must be greater than 0");

        // First stage activation bypass this condition
        if (currentStageId > 0) {
            require(
                stages[currentStageId].isActive == false,
                "Current stage is still active"
            );
        }
        currentStageId++;

        // check token balance in contract

        stages[currentStageId] = Stage({
            tokensAllocated: tokenAllocation,
            tokensSold: 0,
            rate: rate,
            startTime: block.timestamp,
            endTime: 0,
            amountRaised: 0,
            isActive: true,
            referrerBonusAmount: 0
        });
        emit StageStarted(currentStageId, tokenAllocation, rate);
    }

    function updateTokenAddress(address newTokenAddress) external onlyOwner {
        require(newTokenAddress != address(0), "Invalid token address");
        token = IERC20Upgradeable(newTokenAddress);
        emit TokenAddressupdated(newTokenAddress);
    }

    function updateTreasury(address payable newTreasury) external onlyOwner {
        require(newTreasury != address(0), "Invalid treasury address");
        treasury = newTreasury;
        emit TreasuryUpdated(newTreasury);
    }

    function pausePresale() external onlyOwner {
        _pause();
        emit PresalePaused();
    }

    function resumePresale() external onlyOwner {
        _unpause();
        emit PresaleResumed();
    }

    function updateVestingDuration(
        uint256 newVestingDuration
    ) external onlyOwner {
        require(
            newVestingDuration > cliffDuration,
            "Vesting duration must be greater than cliff duration"
        );
        vestingDuration = newVestingDuration;
        emit VestingParametersUpdated(newVestingDuration, cliffDuration);
    }

    function updateCliffDuration(uint256 newCliffDuration) external onlyOwner {
        cliffDuration = newCliffDuration;
        emit VestingParametersUpdated(vestingDuration, newCliffDuration);
    }

    function updatePresaleStageParameters(
        uint256 newTokenAllocated,
        uint256 newRate
    ) external onlyOwner {
        stages[currentStageId].tokensAllocated = newTokenAllocated;
        stages[currentStageId].rate = newRate;
        emit StageParameterUpdated(newTokenAllocated, newRate);
    }

    function updateMinMaxPurchase(
        uint256 newMinPurchase,
        uint256 newMaxPurchase
    ) external onlyOwner {
        require(newMinPurchase > 0, "Minimum purchase must be greater than 0");
        require(
            newMaxPurchase > newMinPurchase,
            "Maximum purchase must be greater than minimum purchase"
        );

        minPurchase = newMinPurchase;
        maxPurchase = newMaxPurchase;

        emit MinMaxPurchaseUpdated(newMinPurchase, newMaxPurchase);
    }

    function updateVestingPercentage(
        uint256 newVestingPercentage
    ) external onlyOwner {
        vestingPercentage = newVestingPercentage;

        emit VestingPercentageUpdated(newVestingPercentage);
    }

    function delistPaymentTokens(address[] calldata tokens) external onlyOwner {
        for (uint256 i = 0; i < tokens.length; i++) {
            whitelistedTokens[tokens[i]] = false;
            emit TokenDelisted(tokens[i]);
        }
    }

    function getLatestPrice() public view returns (uint256) {
        (, int256 price, , , ) = ethDataFeed.latestRoundData();
        return uint256(price * (10 ** 10)); // Coversion to 18 decimals
    }

    function buyToken(
        address tokenAddress,
        uint256 usdAmount
    )
        external
        payable
        nonReentrant
        onlyDuringPresale
        onlyWhenStageActive
        whenNotPaused
        onlyWhitelistedOrEther(tokenAddress)
    {
        require(
            usdAmount >= minPurchase && usdAmount <= maxPurchase,
            "Amount out of range"
        );

        Stage storage stage = stages[currentStageId];

        uint tokenAmount = (usdAmount * 1 ether) / stage.rate; // Here make sure min purchase is above 1 usdt token
        require(
            (stage.tokensAllocated - stage.tokensSold) >= tokenAmount,
            "Not enough tokens in stage"
        );

        // Stage Data
        stage.tokensSold += tokenAmount;
        stage.amountRaised += usdAmount;

        // User Data
        User storage userData = users[msg.sender];
        userData.tokensAllocated += tokenAmount;
        userData.usdInvested += usdAmount;

        contributions[msg.sender][tokenAddress] += usdAmount;

        // Transfer before state changes
        ERC20Upgradeable(tokenAddress).safeTransferFrom(
            msg.sender,
            treasury,
            usdAmount
        );
    }

    receive() external payable {
        revert(
            "Use buyTokensWithETH or buyTokensWithTokens to purchase tokens"
        );
    }

    function buyTokensETH()
        external
        payable
        nonReentrant
        onlyDuringPresale
        onlyWhenStageActive
        whenNotPaused
        onlyWhitelistedOrEther(address(0))
    {
        uint256 ethUsdRate = getLatestPrice();
        // 18 decimals * 18 decimals * 6 decimals / 36 decimals
        uint256 usdAmount = (msg.value * ethUsdRate) / 10 ** 30;
        require(
            usdAmount >= minPurchase && usdAmount <= maxPurchase,
            "Amount out of range"
        );

        Stage storage stage = stages[currentStageId];
        uint256 tokenAmount = (usdAmount * 1 ether) / stage.rate; // Here make sure min purchase is above 1 usdt token
        require(
            (stage.tokensAllocated - stage.tokensSold) >= tokenAmount,
            "Not enough tokens in stage"
        );

        //ETH Transfer
        (bool successTreasury, ) = (treasury).call{value: msg.value}("");
        require(successTreasury, "Treasury Transfer failed");

        // Stage Data
        stage.tokensSold += tokenAmount;
        stage.amountRaised += usdAmount;

        // User Data
        User storage userData = users[msg.sender];
        userData.tokensAllocated += tokenAmount;
        userData.usdInvested += usdAmount;

        contributions[msg.sender][address(0)] += msg.value;
    }

    function endPresaleStage() public onlyOwner {
        require(
            stages[currentStageId].isActive,
            "Stage already ended or not started"
        );
        stages[currentStageId].isActive = false;
        emit StageFinalized(currentStageId);
    }

    function finalisePresale() external onlyOwner {
        require(!presaleEnded, "Presale already finalized");
        if (stages[currentStageId].isActive == true) {
            endPresaleStage();
        }
        presaleEnded = true;
        vestingStartTime = block.timestamp;
        emit PresaleFinalized(block.timestamp);
    }

    function releaseClaim() external onlyOwner {
        claimReleased = true;
        emit ClaimReleased();
    }

    function claimTokens() external nonReentrant {
        // Ensure presale is inactive
        require(presaleEnded, "Presale is still active");

        // Ensure Claim allowed
        require(claimReleased, "Claim not released yet");

        uint256 vestedTokensToClaim = claimableTokens(msg.sender);

        require(vestedTokensToClaim > 0, "No tokens to claim at this time");

        // Update claimed tokens
        users[msg.sender].tokensClaimed += vestedTokensToClaim;
        require(
            token.balanceOf(address(this)) >= vestedTokensToClaim,
            "Insufficient tokens in contract"
        );
        token.safeTransfer(msg.sender, vestedTokensToClaim);

        emit TokensClaimed(msg.sender, vestedTokensToClaim);
    }

    function claimableTokens(address user) public view returns (uint256) {
        // Should have purchased token during presale
        User storage userData = users[user];
        require(userData.tokensAllocated > 0, "No tokens to claim");

        // Calculate cliff end time
        uint256 cliffEndTime = vestingStartTime + cliffDuration;
        uint initialReleaseTokens = (userData.tokensAllocated *
            (100 - vestingPercentage)) / 100;

        //Instead of require if can be used
        if ((block.timestamp >= cliffEndTime) && vestingStartTime != 0) {
            //require((block.timestamp >= cliffEndTime) && vestingStartTime != 0, "Cliff duration not passed");

            uint256 vestingEndTime = vestingStartTime + vestingDuration; // Calculate vesting end time

            uint256 elapsedTime = block.timestamp - vestingStartTime; // Calculate elapsed time since cliff end

            uint256 vestedTokens;

            // If vesting ended, claim all remaining tokens
            if (block.timestamp >= vestingEndTime) {
                vestedTokens =
                    userData.tokensAllocated -
                    userData.tokensClaimed;
            } else {
                vestedTokens =
                    ((userData.tokensAllocated - initialReleaseTokens) *
                        elapsedTime) /
                    vestingDuration; // Calculate vested tokens linearly
                vestedTokens += initialReleaseTokens;
                vestedTokens -= userData.tokensClaimed; // Subtract already claimed tokens
            }

            return vestedTokens;
        } else if ((block.timestamp < cliffEndTime) && vestingStartTime != 0) {
            // Cliff has not passed but check if initial release can be claimed
            if (userData.tokensClaimed == 0) {
                // The user can claim the initial release tokens if not claimed already
                return initialReleaseTokens;
            } else {
                return 0;
            }
        } else {
            return 0;
        }
    }

    function withdrawAccidentalFunds(address tokenAddress) external onlyOwner {
        if (tokenAddress == address(0)) {
            uint256 balance = address(this).balance;
            treasury.transfer(balance);
            emit AccidentalTokenWithdrawn(treasury, address(0), balance);
        } else {
            IERC20Upgradeable tokenContract = IERC20Upgradeable(tokenAddress);
            uint256 balance = tokenContract.balanceOf(address(this));
            tokenContract.safeTransfer(treasury, balance);
            emit AccidentalTokenWithdrawn(treasury, tokenAddress, balance);
        }
    }
}