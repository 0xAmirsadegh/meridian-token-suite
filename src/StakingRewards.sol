// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title StakingRewards
/// @notice Stake a token and earn rewards streamed linearly over a reward period.
///         Rewards are shared pro rata to each staker's balance, second by second.
/// @dev Based on the battle-tested Synthetix StakingRewards accounting model, rewritten
///      for Solidity 0.8 / OpenZeppelin 5 with custom errors and 2-step ownership.
///      - Reward funds are pulled from the owner in `notifyRewardAmount`, so the contract
///        is always funded for what it promises, even when staking and reward token are
///        the same token.
///      - Pausing blocks new stakes only. Withdrawals and claims always remain open,
///        so users can never be locked in.
///      - Known property of this model: rewards streamed while nobody is staked are not
///        distributed. Start a reward period after the first stakes arrive.
contract StakingRewards is Ownable2Step, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;

    uint256 private constant PRECISION = 1e18;

    IERC20 public immutable stakingToken;
    IERC20 public immutable rewardsToken;

    /// @notice Length of each reward period in seconds.
    uint256 public rewardsDuration;
    /// @notice Timestamp when the current reward period ends.
    uint256 public periodFinish;
    /// @notice Rewards distributed per second during the current period.
    uint256 public rewardRate;
    uint256 public lastUpdateTime;
    uint256 public rewardPerTokenStored;

    uint256 public totalStaked;
    mapping(address account => uint256) public balanceOf;
    mapping(address account => uint256) public userRewardPerTokenPaid;
    mapping(address account => uint256) public rewards;

    event Staked(address indexed account, uint256 amount);
    event Withdrawn(address indexed account, uint256 amount);
    event RewardPaid(address indexed account, uint256 reward);
    event RewardAdded(uint256 reward, uint256 periodFinish);
    event RewardsDurationUpdated(uint256 newDuration);
    event Recovered(address indexed token, uint256 amount);

    error ZeroAddress();
    error ZeroAmount();
    error InvalidDuration();
    error InsufficientStake(uint256 requested, uint256 available);
    error RewardPeriodActive(uint256 periodFinish);
    error RewardRateTooLow();
    error CannotRecoverPoolToken();

    constructor(IERC20 stakingToken_, IERC20 rewardsToken_, uint256 rewardsDuration_, address initialOwner)
        Ownable(initialOwner)
    {
        if (address(stakingToken_) == address(0) || address(rewardsToken_) == address(0)) revert ZeroAddress();
        if (rewardsDuration_ == 0) revert InvalidDuration();
        stakingToken = stakingToken_;
        rewardsToken = rewardsToken_;
        rewardsDuration = rewardsDuration_;
    }

    modifier updateReward(address account) {
        rewardPerTokenStored = rewardPerToken();
        lastUpdateTime = lastTimeRewardApplicable();
        if (account != address(0)) {
            rewards[account] = earned(account);
            userRewardPerTokenPaid[account] = rewardPerTokenStored;
        }
        _;
    }

    // ----------------------------------------------------------------------
    // Views
    // ----------------------------------------------------------------------

    function lastTimeRewardApplicable() public view returns (uint256) {
        return block.timestamp < periodFinish ? block.timestamp : periodFinish;
    }

    /// @notice Accumulated rewards per staked token, scaled by 1e18.
    function rewardPerToken() public view returns (uint256) {
        if (totalStaked == 0) return rewardPerTokenStored;
        return
            rewardPerTokenStored + ((lastTimeRewardApplicable() - lastUpdateTime) * rewardRate * PRECISION)
                / totalStaked;
    }

    /// @notice Rewards an account can claim right now.
    function earned(address account) public view returns (uint256) {
        return
            (balanceOf[account] * (rewardPerToken() - userRewardPerTokenPaid[account])) / PRECISION + rewards[account];
    }

    /// @notice Total rewards distributed over one full period at the current rate.
    function getRewardForDuration() external view returns (uint256) {
        return rewardRate * rewardsDuration;
    }

    // ----------------------------------------------------------------------
    // User actions
    // ----------------------------------------------------------------------

    function stake(uint256 amount) external nonReentrant whenNotPaused updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        totalStaked += amount;
        balanceOf[msg.sender] += amount;
        stakingToken.safeTransferFrom(msg.sender, address(this), amount);
        emit Staked(msg.sender, amount);
    }

    function withdraw(uint256 amount) public nonReentrant updateReward(msg.sender) {
        if (amount == 0) revert ZeroAmount();
        uint256 balance = balanceOf[msg.sender];
        if (amount > balance) revert InsufficientStake(amount, balance);
        totalStaked -= amount;
        balanceOf[msg.sender] = balance - amount;
        stakingToken.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function getReward() public nonReentrant updateReward(msg.sender) {
        uint256 reward = rewards[msg.sender];
        if (reward > 0) {
            rewards[msg.sender] = 0;
            rewardsToken.safeTransfer(msg.sender, reward);
            emit RewardPaid(msg.sender, reward);
        }
    }

    /// @notice Withdraw the full stake and claim all rewards in one transaction.
    function exit() external {
        withdraw(balanceOf[msg.sender]);
        getReward();
    }

    // ----------------------------------------------------------------------
    // Owner actions
    // ----------------------------------------------------------------------

    /// @notice Fund a new reward period (or top up the running one).
    ///         The owner must have approved `reward` tokens to this contract.
    function notifyRewardAmount(uint256 reward) external onlyOwner nonReentrant updateReward(address(0)) {
        if (reward == 0) revert ZeroAmount();

        if (block.timestamp >= periodFinish) {
            rewardRate = reward / rewardsDuration;
        } else {
            uint256 leftover = (periodFinish - block.timestamp) * rewardRate;
            rewardRate = (reward + leftover) / rewardsDuration;
        }
        if (rewardRate == 0) revert RewardRateTooLow();

        lastUpdateTime = block.timestamp;
        periodFinish = block.timestamp + rewardsDuration;

        rewardsToken.safeTransferFrom(msg.sender, address(this), reward);

        emit RewardAdded(reward, periodFinish);
    }

    /// @notice Change the length of future reward periods. Only between periods.
    function setRewardsDuration(uint256 newDuration) external onlyOwner {
        if (block.timestamp <= periodFinish) revert RewardPeriodActive(periodFinish);
        if (newDuration == 0) revert InvalidDuration();
        rewardsDuration = newDuration;
        emit RewardsDurationUpdated(newDuration);
    }

    /// @notice Recover tokens sent here by mistake. Pool tokens can never be withdrawn by the owner.
    function recoverERC20(IERC20 tokenToRecover, uint256 amount) external onlyOwner {
        if (tokenToRecover == stakingToken || tokenToRecover == rewardsToken) revert CannotRecoverPoolToken();
        tokenToRecover.safeTransfer(owner(), amount);
        emit Recovered(address(tokenToRecover), amount);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }
}
