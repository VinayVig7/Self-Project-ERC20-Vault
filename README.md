# ERC20 Vault with Reward Token

## Overview

This project implements a secure ERC20 staking vault paired with a custom reward token. Users can stake approved ERC20 tokens (e.g., USDC or any stablecoin), lock them for a configurable duration, and earn rewards based on a flexible reward rate. The vault dynamically supports tokens with varying decimals, ensuring accurate minimum stake requirements and reward calculations.

---

## Features

- **Staking Vault:**
  - Users can stake any ERC20 token (must be approved first).
  - Supports multiple independent stakes per user.
  - Minimum stake enforced based on token decimals (default: 10 tokens).
  - Lock duration configurable by the contract owner.
  - Rewards accrue over time and can be claimed without withdrawing stake.
  - Full withdrawal allowed only after lock duration expires.
  
- **Reward Token:**
  - Custom mintable ERC20 token for rewards.
  - Minting restricted to the vault contract.
  
- **Security & Usability:**
  - Prevents double claiming by resetting stake timers on reward claim.
  - Events emitted on all important state changes (stake, withdraw, rewards).
  - Ownable contract controls key parameters like reward rate.
  - Extensive error handling with custom errors.
  - Comprehensive unit tests covering edge cases and functionality.

---

## Contracts

| Contract        | Description                                         |
|-----------------|-----------------------------------------------------|
| `ERC20Vault`    | Main vault contract managing staking & rewards.    |
| `RewardToken`   | Mintable ERC20 token used as reward currency.       |
| `MockUSDC`      | ERC20 mock token with 6 decimals for testing.       |

---

Clone the repo:

   ```bash
   git clone git@github.com:VinayVig7/Self-Project-ERC20-Vault.git
   ```
## Usage

### Deploy

Deploy the RewardToken first. Then deploy ERC20Vault with the following parameters:

- `stakingTokenAddress`: Address of the ERC20 token to stake (e.g., USDC mock).
- `rewardTokenAddress`: Address of the deployed RewardToken.
- `rewardRate`: Reward rate per second, scaled by token decimals precision.
- `lockDuration`: Lock period in seconds (e.g., 30 days = 2592000).

Example constructor call:

```solidity
ERC20Vault vault = new ERC20Vault(
    address(stakingToken),
    address(rewardToken),
    rewardRate,
    lockDuration
);
```
## Interact

- **Stake tokens:**  
  Approve vault for amount then call `vault.stake(amount)`.

- **Claim rewards without withdrawing:**  
  Call `vault.claimRewards()` to mint accumulated rewards and reset stake timers.

- **Withdraw staked tokens + rewards:**  
  After lock duration, call `vault.withdrawAll()` to retrieve tokens and rewards.

- **Check rewards:**  
  Use `vault.rewardsLeftToClaim(address)` to view pending rewards.

- **Admin:**  
  Owner can update reward rate via `vault.adminFunction(newRewardRate)`.

## Important Notes

- The vault supports tokens with any decimals by dynamically reading `decimals()` from the staking token contract and adjusting precision internally.
- Rewards are calculated based on staking time and amount, factoring in decimals for precision.
- Resetting `startTime` on claim prevents reward exploitation through multiple claims over the same time period.
- Stake entries are stored in arrays per user to support multiple stakes.
- Removing stakes uses an efficient swap-and-pop approach.

## Testing

Tests are written using Foundry and cover:

- Staking with various amounts and tokens.
- Reward calculation accuracy.
- Lock duration enforcement.
- Withdrawal logic and edge cases.
- Admin functions and access control.
- Preventing double reward claims.

## License

MIT License

## Author

Vinay Vig
