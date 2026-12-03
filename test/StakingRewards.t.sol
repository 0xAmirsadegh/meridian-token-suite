// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {MeridianToken} from "../src/MeridianToken.sol";
import {StakingRewards} from "../src/StakingRewards.sol";

contract StakingRewardsTest is Test {
    MeridianToken internal token;
    StakingRewards internal staking;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant DURATION = 30 days;
    uint256 internal constant REWARD = 30_000 ether;
    uint256 internal constant USER_FUNDS = 1_000_000 ether;
    // rewardRate is rounded down, so a tiny amount (< DURATION wei) may stay undistributed.
    uint256 internal constant TOLERANCE = 1e15;

    function setUp() public {
        vm.warp(1_700_000_000);
        token = new MeridianToken(owner);
        // Same token for staking and rewards: the most common launch setup.
        staking = new StakingRewards(token, token, DURATION, owner);

        vm.startPrank(owner);
        token.transfer(alice, USER_FUNDS);
        token.transfer(bob, USER_FUNDS);
        token.approve(address(staking), type(uint256).max);
        vm.stopPrank();

        vm.prank(alice);
        token.approve(address(staking), type(uint256).max);
        vm.prank(bob);
        token.approve(address(staking), type(uint256).max);
    }

    function _stake(address who, uint256 amount) internal {
        vm.prank(who);
        staking.stake(amount);
    }

    function _notify(uint256 amount) internal {
        vm.prank(owner);
        staking.notifyRewardAmount(amount);
    }

    // ------------------------------------------------------------------
    // Staking basics
    // ------------------------------------------------------------------

    function test_StakeAndWithdraw() public {
        _stake(alice, 100 ether);
        assertEq(staking.balanceOf(alice), 100 ether);
        assertEq(staking.totalStaked(), 100 ether);

        vm.prank(alice);
        staking.withdraw(40 ether);
        assertEq(staking.balanceOf(alice), 60 ether);
        assertEq(token.balanceOf(alice), USER_FUNDS - 60 ether);
    }

    function test_RevertWhen_WithdrawMoreThanStaked() public {
        _stake(alice, 10 ether);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(StakingRewards.InsufficientStake.selector, 11 ether, 10 ether));
        staking.withdraw(11 ether);
    }

    function test_RevertWhen_StakeZero() public {
        vm.prank(alice);
        vm.expectRevert(StakingRewards.ZeroAmount.selector);
        staking.stake(0);
    }

    // ------------------------------------------------------------------
    // Reward distribution
    // ------------------------------------------------------------------

    function test_SoleStakerEarnsWholeReward() public {
        _stake(alice, 100 ether);
        _notify(REWARD);

        vm.warp(block.timestamp + DURATION);
        assertApproxEqAbs(staking.earned(alice), REWARD, TOLERANCE);
    }

    function test_RewardsSplitProRata() public {
        _stake(alice, 100 ether);
        _stake(bob, 300 ether);
        _notify(REWARD);

        vm.warp(block.timestamp + DURATION);
        assertApproxEqAbs(staking.earned(alice), REWARD / 4, TOLERANCE);
        assertApproxEqAbs(staking.earned(bob), (REWARD * 3) / 4, TOLERANCE);
    }

    function test_LateStakerOnlyEarnsFromJoinTime() public {
        _stake(alice, 100 ether);
        _notify(REWARD);

        vm.warp(block.timestamp + DURATION / 2);
        _stake(bob, 100 ether);
        vm.warp(block.timestamp + DURATION / 2);

        // Alice: full first half + half of second half = 75%. Bob: 25%.
        assertApproxEqAbs(staking.earned(alice), (REWARD * 3) / 4, TOLERANCE);
        assertApproxEqAbs(staking.earned(bob), REWARD / 4, TOLERANCE);
    }

    function test_NoRewardsAccrueAfterPeriodEnds() public {
        _stake(alice, 100 ether);
        _notify(REWARD);

        vm.warp(block.timestamp + DURATION);
        uint256 atEnd = staking.earned(alice);
        vm.warp(block.timestamp + 365 days);
        assertEq(staking.earned(alice), atEnd);
    }

    function test_TopUpExtendsPeriodAndAddsLeftover() public {
        _stake(alice, 100 ether);
        _notify(REWARD);

        vm.warp(block.timestamp + DURATION / 2);
        _notify(REWARD); // half of the first reward is left over + new reward

        assertEq(staking.periodFinish(), block.timestamp + DURATION);
        vm.warp(block.timestamp + DURATION);
        assertApproxEqAbs(staking.earned(alice), REWARD * 2, TOLERANCE);
    }

    function test_GetRewardPaysOut() public {
        _stake(alice, 100 ether);
        _notify(REWARD);
        vm.warp(block.timestamp + DURATION);

        uint256 before = token.balanceOf(alice);
        uint256 owed = staking.earned(alice);
        vm.prank(alice);
        staking.getReward();

        assertEq(token.balanceOf(alice) - before, owed);
        assertEq(staking.earned(alice), 0);
    }

    function test_ExitWithdrawsAndClaims() public {
        _stake(alice, 100 ether);
        _notify(REWARD);
        vm.warp(block.timestamp + DURATION);

        uint256 owed = staking.earned(alice);
        vm.prank(alice);
        staking.exit();

        assertEq(staking.balanceOf(alice), 0);
        assertEq(token.balanceOf(alice), USER_FUNDS + owed);
    }

    // ------------------------------------------------------------------
    // Admin & safety
    // ------------------------------------------------------------------

    function test_PauseBlocksStakingButNotWithdrawals() public {
        _stake(alice, 100 ether);

        vm.prank(owner);
        staking.pause();

        vm.prank(bob);
        vm.expectRevert(Pausable.EnforcedPause.selector);
        staking.stake(1 ether);

        // Users can always get their funds out.
        vm.prank(alice);
        staking.withdraw(100 ether);
        assertEq(token.balanceOf(alice), USER_FUNDS);
    }

    function test_RevertWhen_ChangingDurationMidPeriod() public {
        _notify(REWARD);
        uint256 finish = staking.periodFinish(); // read before vm.prank, which only applies to the next call
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(StakingRewards.RewardPeriodActive.selector, finish));
        staking.setRewardsDuration(7 days);
    }

    function test_RevertWhen_OwnerRecoversPoolToken() public {
        vm.prank(owner);
        vm.expectRevert(StakingRewards.CannotRecoverPoolToken.selector);
        staking.recoverERC20(token, 1);
    }

    function test_RevertWhen_RewardRateRoundsToZero() public {
        vm.prank(owner);
        vm.expectRevert(StakingRewards.RewardRateTooLow.selector);
        staking.notifyRewardAmount(DURATION - 1);
    }

    // ------------------------------------------------------------------
    // Fuzz: solvency
    // ------------------------------------------------------------------

    /// Staked principal plus every claim must always be covered, even though
    /// staking and reward token are the same token.
    function testFuzz_AlwaysSolvent(uint256 aliceStake, uint256 bobStake, uint256 reward, uint256 bobJoinsAfter)
        public
    {
        aliceStake = bound(aliceStake, 1 ether, USER_FUNDS);
        bobStake = bound(bobStake, 1 ether, USER_FUNDS);
        reward = bound(reward, DURATION, 10_000_000 ether);
        bobJoinsAfter = bound(bobJoinsAfter, 0, DURATION);

        _stake(alice, aliceStake);
        _notify(reward);
        vm.warp(block.timestamp + bobJoinsAfter);
        _stake(bob, bobStake);
        vm.warp(block.timestamp + DURATION);

        uint256 totalOwed = staking.earned(alice) + staking.earned(bob);
        assertLe(totalOwed, reward);

        vm.prank(alice);
        staking.exit();
        vm.prank(bob);
        staking.exit();

        assertEq(staking.totalStaked(), 0);
        // Whatever remains is undistributed rounding dust, never a shortfall.
        assertEq(token.balanceOf(address(staking)), reward - totalOwed);
    }
}
