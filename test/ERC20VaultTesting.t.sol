// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20Vault} from "../src/ERC20Vault.sol";
import {RewardToken} from "../src/RewardToken.sol";
import {MockUSDC} from "../src/MockUSDC.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract ERC20VaultTest is Test {
    ERC20Vault vault;
    RewardToken rewardTokenAddress;
    MockUSDC stakingTokenAddress;
    uint256 rewardRate = 1e13;
    uint256 lockDuration = 1 weeks;
    uint256 expectedPrecision = 1e6;
    uint256 expectedTokens = 10 * expectedPrecision;
    address USER = makeAddr("user");

    function setUp() public {
        rewardTokenAddress = new RewardToken();
        stakingTokenAddress = new MockUSDC();
        vault = new ERC20Vault(
            address(stakingTokenAddress),
            address(rewardTokenAddress),
            rewardRate,
            lockDuration
        );
        rewardTokenAddress.grantMintRole(address(vault));
    }

    function testConstructor() public view {
        // Assert
        assertEq(vault.PRECISION(), expectedPrecision);
        assertEq(vault.minimumAmount(), expectedTokens);
        assertEq(
            address(vault.i_stakingTokenAddress()),
            address(stakingTokenAddress)
        );
        assertEq(
            address(vault.i_rewardTokenAddress()),
            address(rewardTokenAddress)
        );
        assertEq(vault.i_lockDuration(), lockDuration);
    }

    function testStake() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        vm.stopPrank();

        // Assert
        (uint256 storedAmount, uint256 storedStartTime) = vault.stakes(USER, 0);
        assertEq(storedAmount, amount);
        assertEq(storedStartTime, block.timestamp);
    }

    function testStakeDoesntWorkIfTokenNotApproved() public {
        // Arrange, Act
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__TokenNotApproved.selector);
        vault.stake(amount);
    }

    function testStakeRequiresMinimumAmount() public {
        // Arrange
        uint256 amount = 11e6;
        uint256 lessAmountForTesting = 1e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.prank(USER);
        stakingTokenAddress.approve(address(vault), amount);

        // Assert
        vm.prank(USER);
        vm.expectRevert(
            ERC20Vault.ERC20Vault__MinimumAmountToStakeIs10USDC.selector
        );
        vault.stake(lessAmountForTesting);
    }

    function testStakeRevertsIfDepositAmountFailed() public {
        // Arrange
        uint256 amount = 11e6;

        // Mock transferFrom to always return false
        vm.mockCall(
            address(stakingTokenAddress),
            abi.encodeWithSelector(
                IERC20.transferFrom.selector,
                USER,
                address(vault),
                amount
            ),
            abi.encode(false)
        );
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.prank(USER);
        stakingTokenAddress.approve(address(vault), amount);

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__DepositFailed.selector);
        vault.stake(amount);
    }

    function testWithdrawAll() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        vm.warp(lockDuration + 1 minutes);
        uint256 rewardAmount = vault.rewardsLeftToClaim(USER);
        vault.withdrawAll();
        vm.stopPrank();

        // Assert
        assertEq(stakingTokenAddress.balanceOf(USER), amount);
        assertEq(rewardTokenAddress.balanceOf(USER), rewardAmount);
    }

    function testWithdrawNotPossibleIfTokensAreLocked() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        // vm.warp(lockDuration + 1 minutes);  // we are not warping time so we can get revert
        vm.stopPrank();

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__TokensAreLocked.selector);
        vault.withdrawAll();
    }

    function testWithdrawFailedIfNotStaked() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        // vault.stake(amount); not staking for revert
        vm.warp(lockDuration + 1 minutes);
        vm.stopPrank();

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__NothingToClaim.selector);
        vault.withdrawAll();
    }

    function testWithdrawFailsIfTransferFailed() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Mock transfer to always return false
        vm.mockCall(
            address(stakingTokenAddress),
            abi.encodeWithSelector(IERC20.transfer.selector, USER, amount),
            abi.encode(false)
        );

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        vm.warp(lockDuration + 1 minutes);
        vm.stopPrank();

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__WithdrawTransferFailed.selector);
        vault.withdrawAll();
    }

    function testClaimReward() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        vm.warp(2 days);
        vault.claimRewards();
        vm.stopPrank();

        // Assert
        uint256 rewardLeft = vault.rewardsLeftToClaim(USER);
        assertEq(rewardLeft, 0);
    }

    function testClaimRewardsNotPossibleIfNotStaked() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        // vault.stake(amount); // Not staked
        vm.warp(2 days);
        vm.stopPrank();

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__NothingToClaim.selector);
        vault.claimRewards();
    }

    function testClaimRewardsFailsIfNoRewardToClaim() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount); // Not staked
        vm.warp(2 days);
        vault.claimRewards();
        vm.stopPrank();

        // Assert
        vm.prank(USER);
        vm.expectRevert(ERC20Vault.ERC20Vault__NothingToClaim.selector);
        vault.claimRewards();
    }

    function testAdminFunctionRevertsIfInvalidInterestRateIsSet() public {
        // Arrange, Act
        uint256 newInterest = 0;

        // Assert
        vm.expectRevert(ERC20Vault.ERC20Vault__InvalidInterestRate.selector);
        vault.adminFunction(newInterest);
    }

    function testAdminFunction() public {
        // Arrange, Act
        uint256 newInterest = 1e12;

        // Assert
        vault.adminFunction(newInterest);
    }

    function getTotalStaked() public {
        // Arrange
        uint256 amount = 11e6;
        stakingTokenAddress.mint(USER, amount);

        // Act
        vm.startPrank(USER);
        stakingTokenAddress.approve(address(vault), amount);
        vault.stake(amount);
        vm.stopPrank();

        // Assert
        uint256 totalStaked = vault.getTotalStaked(USER);
        assertEq(totalStaked, amount);
    }

    function testRewardToken() public {
        uint256 amountMoreThanMaxSupply = 100_000_001 ether;
        rewardTokenAddress.grantMintRole(address(this));
        vm.expectRevert(RewardToken.RewardToken___MaxSupplyMinted.selector);
        rewardTokenAddress.mint(address(this), amountMoreThanMaxSupply);
    }
}
