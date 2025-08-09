// Layout of Contract:
// version
// imports
// interfaces, libraries, contracts
// errors
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// internal & private view & pure functions
// external & public view & pure functions

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {RewardToken} from "./RewardToken.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

/// @title ERC20 Vault Contract
/// @author Vinay Vig
/// @notice This contract allows users to stake ERC20 tokens, earn rewards over time,
/// and withdraw both principal and accrued rewards after a lock period.
/// @dev Implements staking, reward calculation, and admin-controlled reward rate updates.

contract ERC20Vault is Ownable {
    ////////////
    // errors //
    ///////////
    error ERC20Vault__TokenNotApproved();
    error ERC20Vault__MinimumAmountToStakeIs10USDC();
    error ERC20Vault__DepositFailed();
    error ERC20Vault__WithdrawFailedUnknownUser();
    error ERC20Vault__NothingToWithdraw();
    error ERC20Vault__TokensAreLocked();
    error ERC20Vault__NothingToClaim();
    error ERC20Vault__WithdrawTransferFailed();
    error ERC20Vault__InvalidInterestRate();

    ////////////////////
    // Type Variables //
    ///////////////////
    /// @notice Holds details of a user's individual stake.
    /// @param amount The staked token amount.
    /// @param startTime The timestamp when staking began.
    struct StakeInfo {
        uint256 amount;
        uint256 startTime;
    }

    /////////////////////
    // State Variables //
    ////////////////////
    uint256 public immutable PRECISION; // matches token decimals
    uint256 public immutable minimumAmount; // based on token decimals
    uint8 public immutable i_tokenDecimals;
    IERC20 public immutable i_stakingTokenAddress;
    RewardToken public immutable i_rewardTokenAddress;
    uint256 public immutable i_lockDuration;
    uint256 private s_rewardRate;

    mapping(address => StakeInfo[]) public stakes;

    ////////////
    // Events //
    ///////////
    event Staked(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event RewardClaimed(address indexed user, uint256 amount);
    event RewardRateUpdated(uint256 oldRate, uint256 newRate);

    ///////////////
    // Functions //
    //////////////
    /**
     * @notice Initializes the ERC20Vault contract with staking and reward token addresses, reward rate, and lock duration.
     * @dev
     * - Sets immutable references to staking and reward token contracts.
     * - Adapts `PRECISION` and `minimumAmount` to match the staking token's decimals dynamically (e.g., 6 for USDC, 18 for DAI).
     * - Uses OpenZeppelin's `Ownable` to make certain functions restricted to the contract owner.
     * @param stakingTokenAddress The ERC20 token address to be staked (e.g., USDC, DAI).
     * @param rewardTokenAddress The ERC20 reward token address minted as staking rewards.
     * @param rewardRate The reward rate applied in `_calculateRewardObtained`, scaled according to `PRECISION`.
     * @param lockDuration The minimum staking duration in seconds before withdrawal is allowed.
     *
     * Requirements:
     * - `stakingTokenAddress` and `rewardTokenAddress` must be valid ERC20 token contracts.
     * - `rewardRate` should be a positive value that makes sense with the selected `PRECISION`.
     * - `lockDuration` must be set according to the staking rules.
     */
    constructor(
        address stakingTokenAddress,
        address rewardTokenAddress,
        uint256 rewardRate,
        uint256 lockDuration
    ) Ownable(msg.sender) {
        i_stakingTokenAddress = IERC20(stakingTokenAddress);
        i_rewardTokenAddress = RewardToken(rewardTokenAddress);
        i_lockDuration = lockDuration;
        s_rewardRate = rewardRate;
        i_tokenDecimals = IERC20Metadata(stakingTokenAddress).decimals();
        PRECISION = 10 ** i_tokenDecimals;
        minimumAmount = 10 * PRECISION; // 10 tokens regardless of decimals
    }

    /**
     * @notice Allows a user to stake a specified amount of the staking token into the vault.
     * @dev
     * - Requires prior ERC20 approval from the user for the vault to spend tokens.
     * - Enforces a minimum stake amount to avoid spam/insignificant stakes.
     * - Records each stake in an array to allow multiple independent stakes per user.
     * @param amount The number of staking tokens (in smallest unit, e.g., wei) to deposit.
     * @return The amount of tokens successfully staked.
     *
     * Emits a {Staked} event upon successful staking.
     */
    function stake(uint256 amount) public returns (uint256) {
        require(
            i_stakingTokenAddress.allowance(msg.sender, address(this)) >=
                amount,
            ERC20Vault__TokenNotApproved()
        );
        require(
            amount >= minimumAmount,
            ERC20Vault__MinimumAmountToStakeIs10USDC()
        );

        // Transfer staking tokens from user → vault
        bool success = i_stakingTokenAddress.transferFrom(
            msg.sender,
            address(this),
            amount
        );
        require(success, ERC20Vault__DepositFailed());

        // Record the stake
        stakes[msg.sender].push(
            StakeInfo({amount: amount, startTime: block.timestamp})
        );

        emit Staked(msg.sender, amount);

        return amount;
    }

    /**
     * @notice Withdraws all staked tokens and claims all accumulated rewards for the caller.
     * @dev
     * - Loops over all stakes for `msg.sender`.
     * - Ensures each stake's lock period has expired.
     * - Calculates and mints rewards for each stake using `_calculateRewardObtained`.
     * - Removes the stake from storage after processing to keep the array clean.
     * - Transfers the total staked tokens back to the caller.
     *
     * Requirements:
     * - Caller must have at least one active stake (`amount > 0`).
     * - Lock duration must have expired for each stake.
     * - Token transfer must succeed.
     *
     * Emits:
     * - `Withdrawn` event on successful withdrawal.
     */
    function withdrawAll() public {
        StakeInfo[] storage userStakes = stakes[msg.sender];
        uint256 totalAmount;

        // Iterate backwards to safely remove elements
        for (uint256 i = userStakes.length; i > 0; i--) {
            StakeInfo storage stakeInfo = userStakes[i - 1];

            // Ensure lock period passed
            require(
                block.timestamp >= stakeInfo.startTime + i_lockDuration,
                ERC20Vault__TokensAreLocked()
            );

            totalAmount += stakeInfo.amount;

            // Claim reward
            uint256 reward = _calculateRewardObtained(stakeInfo);
            if (reward > 0) {
                i_rewardTokenAddress.mint(msg.sender, reward);
            }

            // Remove stake entry by swapping with the last and popping
            userStakes[i - 1] = userStakes[userStakes.length - 1];
            userStakes.pop();
        }

        require(totalAmount > 0, ERC20Vault__NothingToClaim());

        // Transfer staked tokens back
        bool success = i_stakingTokenAddress.transfer(msg.sender, totalAmount);
        require(success, ERC20Vault__WithdrawTransferFailed());

        emit Withdrawn(msg.sender, totalAmount);
    }

    /**
     * @notice Claims all accumulated rewards for the caller without withdrawing staked tokens.
     * @dev
     * - Loops over all stakes for `msg.sender`.
     * - Calculates rewards using `_calculateRewardObtained`.
     * - Mints total rewards in one transaction to save gas.
     *
     * Requirements:
     * - Caller must have at least one active stake.
     * - `_calculateRewardObtained` must correctly compute claimable rewards.
     *
     * Emits:
     * - `RewardClaimed` event on successful reward claim.
     */
    function claimRewards() public {
        StakeInfo[] storage userStakes = stakes[msg.sender];
        uint256 rewardAmount;

        require(userStakes.length > 0, ERC20Vault__NothingToClaim());

        for (uint256 i = 0; i < userStakes.length; i++) {
            StakeInfo storage stakeInfo = userStakes[i];

            uint256 reward = _calculateRewardObtained(stakeInfo);
            if (reward > 0) {
                rewardAmount += reward;
                stakeInfo.startTime = block.timestamp; // reset timer
            }
        }

        require(rewardAmount > 0, ERC20Vault__NothingToClaim());

        i_rewardTokenAddress.mint(msg.sender, rewardAmount);

        emit RewardClaimed(msg.sender, rewardAmount);
    }

    /**
     * @notice Updates the staking reward rate for the vault.
     * @dev Only callable by the contract owner. Emits {RewardRateUpdated} event.
     * @param newRewardRate The new reward rate to apply for calculating future staking rewards.
     *
     * Requirements:
     * - Caller must be the contract owner.
     * - `newRewardRate` must be greater than zero, otherwise reverts with {ERC20Vault__InvalidInterestRate}.
     *
     * Effects:
     * - Stores the current reward rate in a local variable `oldRate` before updating.
     * - Updates the `s_rewardRate` state variable.
     * - Emits a {RewardRateUpdated} event with both the old and new reward rates.
     */
    function adminFunction(uint256 newRewardRate) external onlyOwner {
        require(newRewardRate > 0, ERC20Vault__InvalidInterestRate());
        uint256 oldRate = s_rewardRate; // store the current rate before update
        s_rewardRate = newRewardRate;

        emit RewardRateUpdated(oldRate, newRewardRate);
    }

    /**
     * @notice Calculates the reward earned for a specific stake.
     * @dev Uses elapsed time since staking and applies the reward rate with a precision factor.
     * @param stakeInfo The StakeInfo struct containing stake amount and start time.
     * @return The total reward earned for this stake in smallest token units (e.g., wei).
     */
    function _calculateRewardObtained(
        StakeInfo memory stakeInfo
    ) private view returns (uint256) {
        uint256 totalSeconds = block.timestamp - stakeInfo.startTime;
        return (totalSeconds * stakeInfo.amount * s_rewardRate) / PRECISION;
    }

    /////////////
    // Getters //
    ////////////
    /**
     * @notice Returns the total amount staked by a specific user.
     * @dev Iterates through all stakes in storage for the user and sums the amounts.
     * @param user Address of the staker whose total staked amount is being queried.
     * @return total The total staked amount for the given user.
     */
    function getTotalStaked(address user) public view returns (uint256 total) {
        StakeInfo[] memory userStakes = stakes[user];
        for (uint256 i = 0; i < userStakes.length; i++) {
            total += userStakes[i].amount;
        }
    }

    function rewardsLeftToClaim(
        address user
    ) external view returns (uint256 totalReward) {
        StakeInfo[] memory userStakes = stakes[user];
        for (uint256 i = 0; i < userStakes.length; i++) {
            totalReward += _calculateRewardObtained(userStakes[i]);
        }
    }
}
