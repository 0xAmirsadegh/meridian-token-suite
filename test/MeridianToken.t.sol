// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MeridianToken} from "../src/MeridianToken.sol";

contract MeridianTokenTest is Test {
    MeridianToken internal token;

    address internal treasury = makeAddr("treasury");
    address internal alice;
    uint256 internal alicePk;
    address internal bob = makeAddr("bob");

    bytes32 internal constant PERMIT_TYPEHASH =
        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");

    function setUp() public {
        vm.warp(1_700_000_000);
        (alice, alicePk) = makeAddrAndKey("alice");
        token = new MeridianToken(treasury);
    }

    function test_MetadataAndSupply() public view {
        assertEq(token.name(), "Meridian");
        assertEq(token.symbol(), "MRD");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), token.MAX_SUPPLY());
        assertEq(token.balanceOf(treasury), token.MAX_SUPPLY());
    }

    function test_RevertWhen_TreasuryIsZero() public {
        vm.expectRevert(MeridianToken.ZeroAddress.selector);
        new MeridianToken(address(0));
    }

    function test_BurnReducesSupply() public {
        vm.prank(treasury);
        token.burn(1_000 ether);
        assertEq(token.totalSupply(), token.MAX_SUPPLY() - 1_000 ether);
    }

    function test_PermitSetsAllowanceWithSignature() public {
        uint256 value = 500 ether;
        uint256 deadline = block.timestamp + 1 hours;
        uint256 nonce = token.nonces(alice);

        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, alice, bob, value, nonce, deadline));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(alicePk, digest);

        // Anyone (e.g. a relayer) can submit the signed permit.
        vm.prank(bob);
        token.permit(alice, bob, value, deadline, v, r, s);

        assertEq(token.allowance(alice, bob), value);
        assertEq(token.nonces(alice), nonce + 1);
    }

    function test_ClockUsesTimestamps() public view {
        assertEq(uint256(token.clock()), block.timestamp);
        assertEq(token.CLOCK_MODE(), "mode=timestamp");
    }

    function test_DelegationCreatesVotingPower() public {
        vm.prank(treasury);
        token.transfer(alice, 1_000 ether);

        // Balances carry no votes until delegated.
        assertEq(token.getVotes(alice), 0);

        vm.prank(alice);
        token.delegate(alice);
        assertEq(token.getVotes(alice), 1_000 ether);

        uint256 snapshot = block.timestamp;
        vm.warp(block.timestamp + 1);

        // Moving tokens moves votes; historical votes stay queryable.
        vm.prank(alice);
        token.transfer(bob, 400 ether);
        assertEq(token.getVotes(alice), 600 ether);
        assertEq(token.getPastVotes(alice, snapshot), 1_000 ether);
    }

    function testFuzz_TransferPreservesSupply(uint256 amount) public {
        amount = bound(amount, 0, token.MAX_SUPPLY());
        vm.prank(treasury);
        token.transfer(alice, amount);
        assertEq(token.balanceOf(alice) + token.balanceOf(treasury), token.totalSupply());
    }
}
