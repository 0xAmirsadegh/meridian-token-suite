// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {MeridianToken} from "../src/MeridianToken.sol";
import {TokenVesting} from "../src/TokenVesting.sol";
import {StakingRewards} from "../src/StakingRewards.sol";

/// @notice Deploys the full suite and (optionally) seeds demo data for the live testnet demo.
/// @dev Uses an encrypted Foundry keystore instead of a raw private key:
///      forge script script/Deploy.s.sol --rpc-url base_sepolia --account deployer --sender <ADDRESS> --broadcast --verify
///      Set SEED_DEMO=false to deploy without demo vesting schedules and rewards.
contract Deploy is Script {
    uint256 internal constant REWARDS_DURATION = 30 days;

    function run() external returns (MeridianToken token, TokenVesting vesting, StakingRewards staking) {
        address deployer = msg.sender;
        bool seedDemo = vm.envOr("SEED_DEMO", true);

        vm.startBroadcast();

        token = new MeridianToken(deployer);
        vesting = new TokenVesting(token, deployer);
        staking = new StakingRewards(token, token, REWARDS_DURATION, deployer);

        if (seedDemo) _seed(token, vesting, staking, deployer);

        vm.stopBroadcast();

        console2.log("MeridianToken  :", address(token));
        console2.log("TokenVesting   :", address(vesting));
        console2.log("StakingRewards :", address(staking));
    }

    /// Demo data so the dashboard has something to show right after deployment.
    function _seed(MeridianToken token, TokenVesting vesting, StakingRewards staking, address deployer) internal {
        uint64 nowTs = uint64(block.timestamp);

        token.approve(address(vesting), type(uint256).max);
        // Team allocation: 12-month cliff, 36-month linear vesting, revocable.
        vesting.createSchedule(deployer, nowTs, 365 days, 3 * 365 days, 150_000_000 ether, true);
        // Advisor allocation: 3-month cliff, 12-month linear vesting, non-revocable.
        vesting.createSchedule(deployer, nowTs, 90 days, 365 days, 20_000_000 ether, false);

        // Stake a little first, then fund a 30-day reward period.
        token.approve(address(staking), type(uint256).max);
        staking.stake(1_000_000 ether);
        staking.notifyRewardAmount(5_000_000 ether);
    }
}
