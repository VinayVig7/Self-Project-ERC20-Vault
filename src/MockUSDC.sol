// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockUSDC is ERC20 {
    constructor() ERC20("Mock USD Coin", "USDC") {
        // Mint some initial supply to the deployer for testing
        _mint(msg.sender, 1_000_000 * (10 ** decimals())); // 1 million USDC
    }

    function decimals() public pure override returns (uint8) {
        return 6; // Match real USDC decimals
    }

    /// @notice Mint new tokens for testing
    /// @dev Anyone can mint in test environment — don't use in production
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
