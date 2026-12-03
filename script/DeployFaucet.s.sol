// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MeridianFaucet} from "../src/MeridianFaucet.sol";

/// @notice Deploys and funds the testnet faucet used by the demo dApp.
/// @dev forge script script/DeployFaucet.s.sol --rpc-url base_sepolia --account deployer --sender <ADDRESS> --broadcast --verify
///      Required env: MRD_TOKEN (token address), RELAYER_ADDRESS (backend wallet that pays users' gas).
///      Optional env (defaults in brackets): FAUCET_TOKENS [50,000,000 MRD], FAUCET_ETH [2 ETH], RELAYER_ETH [0.05 ETH].
contract DeployFaucet is Script {
    uint256 internal constant TOKENS_PER_CLAIM = 1_000 ether;
    uint256 internal constant GAS_DRIP = 0.0002 ether;
    uint256 internal constant COOLDOWN = 1 days;

    function run() external returns (MeridianFaucet faucet) {
        address deployer = msg.sender;
        IERC20 token = IERC20(vm.envAddress("MRD_TOKEN"));
        address relayer = vm.envAddress("RELAYER_ADDRESS");
        uint256 faucetTokens = vm.envOr("FAUCET_TOKENS", uint256(50_000_000 ether));
        uint256 faucetEth = vm.envOr("FAUCET_ETH", uint256(2 ether));
        uint256 relayerEth = vm.envOr("RELAYER_ETH", uint256(0.05 ether));

        vm.startBroadcast();

        faucet = new MeridianFaucet(token, TOKENS_PER_CLAIM, GAS_DRIP, COOLDOWN, deployer);
        faucet.setRelayer(relayer, true);

        require(token.transfer(address(faucet), faucetTokens), "token funding failed");
        (bool fundedFaucet,) = address(faucet).call{value: faucetEth}("");
        require(fundedFaucet, "faucet ETH funding failed");
        (bool fundedRelayer,) = payable(relayer).call{value: relayerEth}("");
        require(fundedRelayer, "relayer ETH funding failed");

        vm.stopBroadcast();

        console2.log("MeridianFaucet :", address(faucet));
        console2.log("Relayer        :", relayer);
    }
}
