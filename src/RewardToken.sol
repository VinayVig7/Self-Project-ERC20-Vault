// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title RewardToken
 * @dev ERC20 token with fixed supply cap, Ownable access control for role assignment,
 *      and AccessControl-based minting permissions. Designed for use as a staking reward token.
 *      Only accounts with the MINT_ROLE can mint new tokens, and total minted supply
 *      cannot exceed the fixed supply limit.
 */
contract RewardToken is ERC20, Ownable, AccessControl {
    ////////////
    // Errors //
    ///////////

    /**
     * @dev Error thrown when attempting to mint beyond the fixed total supply cap.
     */
    error RewardToken___MaxSupplyMinted();

    /////////////////////
    // State Variables //
    ////////////////////

    /// @dev Fixed maximum supply of the token (in smallest units, 18 decimals).
    uint256 private constant fixedSupply = 100_000_000 ether;

    /// @dev Tracks how many tokens have been minted so far.
    uint256 private alreadyMinted;

    /// @dev Role identifier for accounts allowed to mint tokens.
    bytes32 public constant MINT_ROLE = keccak256("MINT_ROLE");

    ///////////////
    // Functions //
    //////////////

    /**
     * @dev Constructor that initializes the ERC20 token with name and symbol,
     *      and sets the deployer as the initial owner.
     */
    constructor() ERC20("Milky Way", "MW") Ownable(msg.sender) {}

    /**
     * @notice Grants the MINT_ROLE to a specified account.
     * @dev Only the contract owner can call this function.
     * @param _account Address to be granted the MINT_ROLE.
     */
    function grantMintRole(address _account) external onlyOwner {
        _grantRole(MINT_ROLE, _account);
    }

    /**
     * @notice Mints new tokens to a specified address.
     * @dev Can only be called by accounts with the MINT_ROLE.
     *      Reverts if minting the requested amount would exceed the fixed supply cap.
     * @param to Address that will receive the newly minted tokens.
     * @param amount Number of tokens to mint (in smallest units, 18 decimals).
     */
    function mint(address to, uint256 amount) public onlyRole(MINT_ROLE) {
        if (alreadyMinted + amount > fixedSupply) {
            revert RewardToken___MaxSupplyMinted();
        }
        alreadyMinted += amount;
        _mint(to, amount);
    }
}
