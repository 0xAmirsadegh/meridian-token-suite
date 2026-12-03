// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {MeridianToken} from "../src/MeridianToken.sol";
import {TokenVesting} from "../src/TokenVesting.sol";

contract TokenVestingTest is Test {
    MeridianToken internal token;
    TokenVesting internal vesting;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal keeper = makeAddr("keeper");

    uint256 internal constant AMOUNT = 1_200_000 ether;
    uint64 internal constant CLIFF = 90 days;
    uint64 internal constant DURATION = 360 days;

    uint64 internal start;

    function setUp() public {
        vm.warp(1_700_000_000);
        start = uint64(block.timestamp);

        token = new MeridianToken(owner);
        vesting = new TokenVesting(token, owner);

        vm.prank(owner);
        token.approve(address(vesting), type(uint256).max);
    }

    function _create(bool revocable) internal returns (uint256 id) {
        vm.prank(owner);
        id = vesting.createSchedule(alice, start, CLIFF, DURATION, AMOUNT, revocable);
    }

    // ------------------------------------------------------------------
    // Creation
    // ------------------------------------------------------------------

    function test_CreateScheduleFundsContract() public {
        uint256 id = _create(true);

        TokenVesting.Schedule memory s = vesting.getSchedule(id);
        assertEq(s.beneficiary, alice);
        assertEq(s.cliff, start + CLIFF);
        assertEq(s.end, start + DURATION);
        assertEq(s.total, AMOUNT);

        assertEq(token.balanceOf(address(vesting)), AMOUNT);
        assertEq(vesting.totalLocked(), AMOUNT);
        assertEq(vesting.schedulesOf(alice).length, 1);
    }

    function test_RevertWhen_NonOwnerCreates() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        vesting.createSchedule(alice, start, CLIFF, DURATION, AMOUNT, false);
    }

    function test_RevertWhen_CliffLongerThanDuration() public {
        vm.prank(owner);
        vm.expectRevert(TokenVesting.CliffExceedsDuration.selector);
        vesting.createSchedule(alice, start, DURATION + 1, DURATION, AMOUNT, false);
    }

    function test_RevertWhen_ZeroDuration() public {
        vm.prank(owner);
        vm.expectRevert(TokenVesting.InvalidDuration.selector);
        vesting.createSchedule(alice, start, 0, 0, AMOUNT, false);
    }

    function test_RevertWhen_UnknownSchedule() public {
        vm.expectRevert(abi.encodeWithSelector(TokenVesting.UnknownSchedule.selector, 7));
        vesting.releasable(7);
    }

    // ------------------------------------------------------------------
    // Vesting curve
    // ------------------------------------------------------------------

    function test_NothingClaimableBeforeCliff() public {
        uint256 id = _create(false);
        vm.warp(start + CLIFF - 1);

        assertEq(vesting.releasable(id), 0);
        vm.expectRevert(abi.encodeWithSelector(TokenVesting.NothingToRelease.selector, id));
        vesting.release(id);
    }

    function test_LinearUnlockAfterCliff() public {
        uint256 id = _create(false);

        vm.warp(start + CLIFF); // 90 / 360 days
        assertEq(vesting.releasable(id), AMOUNT / 4);

        vm.warp(start + 180 days); // 180 / 360 days
        assertEq(vesting.releasable(id), AMOUNT / 2);
    }

    function test_FullyVestedAfterEnd() public {
        uint256 id = _create(false);
        vm.warp(start + DURATION + 30 days);
        assertEq(vesting.releasable(id), AMOUNT);
    }

    function test_AnyoneCanReleaseToBeneficiary() public {
        uint256 id = _create(false);
        vm.warp(start + 180 days);

        vm.prank(keeper);
        uint256 released = vesting.release(id);

        assertEq(released, AMOUNT / 2);
        assertEq(token.balanceOf(alice), AMOUNT / 2);
        assertEq(token.balanceOf(keeper), 0);
        assertEq(vesting.totalLocked(), AMOUNT / 2);
    }

    function test_MultipleReleasesSumToTotal() public {
        uint256 id = _create(false);

        vm.warp(start + 120 days);
        vesting.release(id);
        vm.warp(start + 250 days);
        vesting.release(id);
        vm.warp(start + DURATION);
        vesting.release(id);

        assertEq(token.balanceOf(alice), AMOUNT);
        assertEq(vesting.totalLocked(), 0);
        assertEq(token.balanceOf(address(vesting)), 0);
    }

    // ------------------------------------------------------------------
    // Revocation
    // ------------------------------------------------------------------

    function test_RevokeKeepsVestedAndRefundsUnvested() public {
        uint256 id = _create(true);
        uint256 ownerBefore = token.balanceOf(owner);

        vm.warp(start + 180 days);
        vm.prank(owner);
        vesting.revoke(id);

        // Owner receives the unvested half back.
        assertEq(token.balanceOf(owner) - ownerBefore, AMOUNT / 2);

        // Beneficiary keeps the vested half, even if they claim much later.
        vm.warp(start + DURATION * 2);
        assertEq(vesting.releasable(id), AMOUNT / 2);
        vesting.release(id);
        assertEq(token.balanceOf(alice), AMOUNT / 2);
        assertEq(vesting.totalLocked(), 0);
    }

    function test_RevertWhen_RevokingNonRevocable() public {
        uint256 id = _create(false);
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(TokenVesting.NotRevocable.selector, id));
        vesting.revoke(id);
    }

    function test_RevertWhen_RevokingTwice() public {
        uint256 id = _create(true);
        vm.startPrank(owner);
        vesting.revoke(id);
        vm.expectRevert(abi.encodeWithSelector(TokenVesting.AlreadyRevoked.selector, id));
        vesting.revoke(id);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // Fuzz / invariants
    // ------------------------------------------------------------------

    function testFuzz_VestedIsMonotonicAndCapped(uint256 amount, uint64 t1, uint64 t2) public {
        amount = bound(amount, 1, token.MAX_SUPPLY());
        t1 = uint64(bound(t1, start, start + DURATION * 2));
        t2 = uint64(bound(t2, t1, start + DURATION * 2));

        vm.prank(owner);
        uint256 id = vesting.createSchedule(alice, start, CLIFF, DURATION, amount, false);

        uint256 v1 = vesting.vestedAmount(id, t1);
        uint256 v2 = vesting.vestedAmount(id, t2);
        assertLe(v1, v2);
        assertLe(v2, amount);
    }

    function testFuzz_ContractAlwaysHoldsLockedTokens(uint64 revokeAt, uint64 claimAt) public {
        uint256 id = _create(true);
        revokeAt = uint64(bound(revokeAt, start, start + DURATION));
        claimAt = uint64(bound(claimAt, revokeAt, start + DURATION * 2));

        vm.warp(revokeAt);
        vm.prank(owner);
        vesting.revoke(id);

        vm.warp(claimAt);
        if (vesting.releasable(id) > 0) vesting.release(id);

        assertEq(token.balanceOf(address(vesting)), vesting.totalLocked());
    }
}
