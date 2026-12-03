// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {ERC20Votes} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";

/// @title MeridianToken (MRD)
/// @notice Fixed-supply ERC-20 with gasless approvals (EIP-2612), holder burning,
///         and on-chain voting power (ERC-5805) ready for DAO governance.
/// @dev The full supply is minted once, at deployment, to a treasury address.
///      There is no mint function and no owner, so the supply can never be inflated.
///      Voting checkpoints use timestamps (ERC-6372 "mode=timestamp"), which behave
///      consistently on Ethereum mainnet and on Layer 2 networks.
contract MeridianToken is ERC20, ERC20Burnable, ERC20Permit, ERC20Votes {
    /// @notice Total and maximum supply: 1,000,000,000 MRD (18 decimals).
    uint256 public constant MAX_SUPPLY = 1_000_000_000 ether;

    error ZeroAddress();

    /// @param treasury Address that receives the entire supply (ideally a multisig).
    constructor(address treasury) ERC20("Meridian", "MRD") ERC20Permit("Meridian") {
        if (treasury == address(0)) revert ZeroAddress();
        _mint(treasury, MAX_SUPPLY);
    }

    /// @notice Voting checkpoints are keyed by block timestamp (ERC-6372).
    function clock() public view override returns (uint48) {
        return uint48(block.timestamp);
    }

    // solhint-disable-next-line func-name-mixedcase
    /// @notice Machine-readable description of the clock (ERC-6372).
    function CLOCK_MODE() public pure override returns (string memory) {
        return "mode=timestamp";
    }

    // ----------------------------------------------------------------------
    // Required overrides (multiple inheritance)
    // ----------------------------------------------------------------------

    function _update(address from, address to, uint256 value) internal override(ERC20, ERC20Votes) {
        super._update(from, to, value);
    }

    function nonces(address owner) public view override(ERC20Permit, Nonces) returns (uint256) {
        return super.nonces(owner);
    }
}
