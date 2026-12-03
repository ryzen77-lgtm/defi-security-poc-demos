// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MockToken} from "../mocks/MockToken.sol";

/// @title FixedEscrow (FIXED version of DemoEscrow)
/// @notice Same staking escrow with exit window + renewal fee, with the
///         fee-window dodge closed. Fixes applied:
///
///         1. `queueWithdrawal` reverts on a zero amount — a zero-amount call
///            can no longer touch the window.
///         2. `queueWithdrawal` reverts while a window is already active —
///            an active window can never be extended by re-queueing.
///         3. If the previous window has lapsed, the renewal fee is settled
///            FIRST (inside `queueWithdrawal`, before any new window opens),
///            so a lapsed window always costs the fee. The fee is unavoidable.
///
///         Synthetic demo only; no live protocol is referenced.
contract FixedEscrow {
    MockToken public immutable token;

    uint256 public constant WINDOW = 7 days;
    uint256 public constant RENEWAL_FEE_BPS = 5; // 0.05% per lapsed window
    uint256 public constant BPS_DENOMINATOR = 10_000;

    mapping(address => uint256) public balanceOf;
    mapping(address => uint256) public queued;
    mapping(address => uint256) public windowEnd;
    uint256 public totalFeesCollected;

    event Staked(address indexed user, uint256 amount);
    event WithdrawalQueued(address indexed user, uint256 amount, uint256 windowEnd);
    event WithdrawalExecuted(address indexed user, uint256 amount, uint256 feePaid);
    event RenewalFeeCharged(address indexed user, uint256 fee);

    constructor(MockToken _token) {
        token = _token;
    }

    function stake(uint256 amount) external {
        require(amount > 0, "FixedEscrow: amount is zero");
        token.transferFrom(msg.sender, address(this), amount);
        balanceOf[msg.sender] += amount;
        emit Staked(msg.sender, amount);
    }

    function queueWithdrawal(uint256 amount) external {
        require(amount > 0, "FixedEscrow: amount is zero");
        require(balanceOf[msg.sender] >= amount, "FixedEscrow: insufficient balance");
        // FIX 2: an active window cannot be extended.
        require(
            windowEnd[msg.sender] == 0 || block.timestamp > windowEnd[msg.sender],
            "FixedEscrow: window already active"
        );
        // FIX 3: a lapsed window settles its fee before a new window opens.
        if (windowEnd[msg.sender] != 0) {
            _chargeFee(msg.sender);
        }
        queued[msg.sender] = amount;
        windowEnd[msg.sender] = block.timestamp + WINDOW;
        emit WithdrawalQueued(msg.sender, amount, windowEnd[msg.sender]);
    }

    function executeWithdrawal() external {
        uint256 amount = queued[msg.sender];
        require(amount > 0, "FixedEscrow: nothing queued");
        require(block.timestamp <= windowEnd[msg.sender], "FixedEscrow: window expired");
        balanceOf[msg.sender] -= amount;
        queued[msg.sender] = 0;
        windowEnd[msg.sender] = 0;
        token.transfer(msg.sender, amount);
        emit WithdrawalExecuted(msg.sender, amount, 0);
    }

    /// @notice Charges the renewal fee for a lapsed window. Callable by anyone.
    function chargeRenewalFee(address user) external returns (uint256 fee) {
        return _chargeFee(user);
    }

    function _chargeFee(address user) internal returns (uint256 fee) {
        if (windowEnd[user] == 0 || block.timestamp <= windowEnd[user]) return 0;
        fee = (balanceOf[user] * RENEWAL_FEE_BPS) / BPS_DENOMINATOR;
        if (fee == 0) return 0;
        balanceOf[user] -= fee;
        totalFeesCollected += fee;
        windowEnd[user] = 0;
        queued[user] = 0;
        emit RenewalFeeCharged(user, fee);
    }
}
