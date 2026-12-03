// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MockToken} from "./mocks/MockToken.sol";

/// @title DemoEscrow (VULNERABLE — educational demo)
/// @notice A staking escrow with an exit window and a renewal fee.
///         Users stake tokens, queue a withdrawal (which opens a 7-day exit
///         window), then execute it. If the window lapses without executing,
///         a renewal fee of 5 bps is charged on the whole balance.
///
///         THE BUG: `queueWithdrawal` resets the exit window on EVERY call,
///         even a zero-amount call, and never charges the renewal fee.
///         A user can call `queueWithdrawal(0)` just before the window ends,
///         forever, and the renewal fee is never charged.
///
///         This is a synthetic demo of the "renewal-fee avoidance" class.
///         No live protocol is referenced.
contract DemoEscrow {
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

    constructor(MockToken _token) {
        token = _token;
    }

    function stake(uint256 amount) external {
        require(amount > 0, "DemoEscrow: amount is zero");
        token.transferFrom(msg.sender, address(this), amount);
        balanceOf[msg.sender] += amount;
        emit Staked(msg.sender, amount);
    }

    /// @dev VULNERABLE: no check on `amount`, and the window is reset on
    ///      every call — including a zero-amount call made just before expiry.
    function queueWithdrawal(uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "DemoEscrow: insufficient balance");
        queued[msg.sender] = amount;
        windowEnd[msg.sender] = block.timestamp + WINDOW;
        emit WithdrawalQueued(msg.sender, amount, windowEnd[msg.sender]);
    }

    function executeWithdrawal() external {
        uint256 amount = queued[msg.sender];
        require(amount > 0, "DemoEscrow: nothing queued");
        require(block.timestamp <= windowEnd[msg.sender], "DemoEscrow: window expired");

        uint256 fee = 0;
        // The fee is only ever charged here, and only if the caller lets the
        // window lapse — which queueWithdrawal(0) makes unnecessary.
        // (In this demo the fee path is reachable only by waiting out a window
        // without re-queueing; see the fixed version for the correct design.)
        balanceOf[msg.sender] -= amount;
        queued[msg.sender] = 0;
        windowEnd[msg.sender] = 0;
        token.transfer(msg.sender, amount);
        emit WithdrawalExecuted(msg.sender, amount, fee);
    }

    /// @notice Charges the renewal fee for a lapsed window. Callable by anyone.
    /// @dev In the vulnerable design this is trivially dodged: the user just
    ///      re-queues (even with 0) before the window ends, so the window
    ///      never lapses and this function never has anything to charge.
    function chargeRenewalFee(address user) external returns (uint256 fee) {
        if (windowEnd[user] == 0 || block.timestamp <= windowEnd[user]) return 0;
        fee = (balanceOf[user] * RENEWAL_FEE_BPS) / BPS_DENOMINATOR;
        if (fee == 0) return 0;
        balanceOf[user] -= fee;
        totalFeesCollected += fee;
        windowEnd[user] = 0;
        queued[user] = 0;
    }
}
