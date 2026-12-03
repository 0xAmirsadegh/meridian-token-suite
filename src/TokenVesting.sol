// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/// @title TokenVesting
/// @notice Multi-beneficiary vesting with a cliff followed by linear unlock.
///         Typical use: team, advisor and investor allocations after a token launch.
/// @dev - Each schedule is funded at creation (tokens are pulled from the owner),
///        so the contract can never promise more tokens than it holds.
///      - Anyone may trigger `release`; tokens always go to the schedule's beneficiary.
///      - Revoking a revocable schedule keeps everything vested so far claimable
///        by the beneficiary and returns only the unvested remainder to the owner.
///      - Designed for standard ERC-20 tokens (no fee-on-transfer or rebasing tokens).
contract TokenVesting is Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    struct Schedule {
        address beneficiary;
        uint64 start; // vesting start (unix timestamp)
        uint64 cliff; // nothing is claimable before this timestamp
        uint64 end; // fully vested at this timestamp
        bool revocable;
        bool revoked;
        uint128 total; // total amount of the schedule (reduced to the vested amount on revoke)
        uint128 released; // amount already sent to the beneficiary
    }

    /// @notice Token being vested.
    IERC20 public immutable token;

    /// @notice Number of schedules created; also the id of the next schedule.
    uint256 public scheduleCount;

    /// @notice Tokens held by this contract that still belong to schedules.
    uint256 public totalLocked;

    mapping(uint256 id => Schedule) private _schedules;
    mapping(address beneficiary => uint256[] ids) private _schedulesOf;

    event ScheduleCreated(
        uint256 indexed id,
        address indexed beneficiary,
        uint256 amount,
        uint64 start,
        uint64 cliff,
        uint64 end,
        bool revocable
    );
    event TokensReleased(uint256 indexed id, address indexed beneficiary, uint256 amount);
    event ScheduleRevoked(uint256 indexed id, uint256 vestedAmount, uint256 refundedAmount);

    error ZeroAddress();
    error ZeroAmount();
    error AmountTooLarge();
    error InvalidDuration();
    error CliffExceedsDuration();
    error UnknownSchedule(uint256 id);
    error NotRevocable(uint256 id);
    error AlreadyRevoked(uint256 id);
    error NothingToRelease(uint256 id);

    constructor(IERC20 token_, address initialOwner) Ownable(initialOwner) {
        if (address(token_) == address(0)) revert ZeroAddress();
        token = token_;
    }

    // ----------------------------------------------------------------------
    // Owner actions
    // ----------------------------------------------------------------------

    /// @notice Create and fund a vesting schedule. The owner must have approved `amount`.
    /// @param beneficiary   Receiver of the vested tokens.
    /// @param start         Unix timestamp when vesting starts (may be in the past or future).
    /// @param cliffDuration Seconds after `start` before anything can be claimed.
    /// @param duration      Total vesting length in seconds, measured from `start`.
    /// @param amount        Total tokens in the schedule.
    /// @param revocable     Whether the owner may revoke the unvested part later.
    /// @return id           Id of the new schedule.
    function createSchedule(
        address beneficiary,
        uint64 start,
        uint64 cliffDuration,
        uint64 duration,
        uint256 amount,
        bool revocable
    ) external onlyOwner nonReentrant returns (uint256 id) {
        if (beneficiary == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();
        if (amount > type(uint128).max) revert AmountTooLarge();
        if (duration == 0) revert InvalidDuration();
        if (cliffDuration > duration) revert CliffExceedsDuration();

        uint64 cliff = start + cliffDuration;
        uint64 end = start + duration;

        id = scheduleCount++;
        _schedules[id] = Schedule({
            beneficiary: beneficiary,
            start: start,
            cliff: cliff,
            end: end,
            revocable: revocable,
            revoked: false,
            total: uint128(amount),
            released: 0
        });
        _schedulesOf[beneficiary].push(id);
        totalLocked += amount;

        token.safeTransferFrom(msg.sender, address(this), amount);

        emit ScheduleCreated(id, beneficiary, amount, start, cliff, end, revocable);
    }

    /// @notice Revoke a revocable schedule. Vested tokens stay claimable by the
    ///         beneficiary; the unvested remainder is returned to the owner.
    function revoke(uint256 id) external onlyOwner nonReentrant {
        Schedule storage s = _getSchedule(id);
        if (!s.revocable) revert NotRevocable(id);
        if (s.revoked) revert AlreadyRevoked(id);

        uint256 vested = _vestedAmount(s, uint64(block.timestamp));
        uint256 refund = uint256(s.total) - vested;

        s.revoked = true;
        s.total = uint128(vested);
        totalLocked -= refund;

        if (refund > 0) token.safeTransfer(owner(), refund);

        emit ScheduleRevoked(id, vested, refund);
    }

    // ----------------------------------------------------------------------
    // Public actions
    // ----------------------------------------------------------------------

    /// @notice Send all currently releasable tokens of a schedule to its beneficiary.
    /// @dev Callable by anyone (e.g. a keeper or the beneficiary).
    function release(uint256 id) external nonReentrant returns (uint256 amount) {
        Schedule storage s = _getSchedule(id);
        amount = _releasable(s);
        if (amount == 0) revert NothingToRelease(id);

        s.released += uint128(amount);
        totalLocked -= amount;

        token.safeTransfer(s.beneficiary, amount);

        emit TokensReleased(id, s.beneficiary, amount);
    }

    // ----------------------------------------------------------------------
    // Views
    // ----------------------------------------------------------------------

    function getSchedule(uint256 id) external view returns (Schedule memory) {
        return _getSchedule(id);
    }

    /// @notice All schedule ids belonging to a beneficiary (for front-ends).
    function schedulesOf(address beneficiary) external view returns (uint256[] memory) {
        return _schedulesOf[beneficiary];
    }

    /// @notice Tokens that can be released right now.
    function releasable(uint256 id) external view returns (uint256) {
        return _releasable(_getSchedule(id));
    }

    /// @notice Tokens vested at a given timestamp (released or not).
    function vestedAmount(uint256 id, uint64 timestamp) external view returns (uint256) {
        return _vestedAmount(_getSchedule(id), timestamp);
    }

    // ----------------------------------------------------------------------
    // Internal
    // ----------------------------------------------------------------------

    function _getSchedule(uint256 id) internal view returns (Schedule storage s) {
        if (id >= scheduleCount) revert UnknownSchedule(id);
        s = _schedules[id];
    }

    function _releasable(Schedule storage s) internal view returns (uint256) {
        return _vestedAmount(s, uint64(block.timestamp)) - s.released;
    }

    function _vestedAmount(Schedule storage s, uint64 timestamp) internal view returns (uint256) {
        if (s.revoked) return s.total; // total was reduced to the vested amount at revoke time
        if (timestamp < s.cliff) return 0;
        if (timestamp >= s.end) return s.total;
        // cliff >= start, so timestamp >= start here; end > start because duration > 0
        return (uint256(s.total) * (timestamp - s.start)) / (s.end - s.start);
    }
}
