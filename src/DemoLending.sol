// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MockToken} from "./mocks/MockToken.sol";

/// @notice Minimal price-feed interface used by the demo lending markets.
///         Prices are 18-decimal USD values (1e18 == $1.00).
interface IPriceFeed {
    function price() external view returns (uint256);
}

/// @title FixedPriceFeed (VULNERABLE — educational demo)
/// @notice Hardcodes the collateral price at exactly $1.00 forever, no matter
///         what the market price actually is. Any asset priced through this
///         feed is valued at $1 by the lending market.
///
///         THE BUG: an LP token whose real market price has fallen below $1
///         (say $0.85) is still counted at $1.00 of collateral, so borrowers
///         can borrow against inflated collateral and leave the market with
///         bad debt it can never recover.
///
///         Synthetic demo only; no live protocol or asset is referenced.
contract FixedPriceFeed is IPriceFeed {
    function price() external pure returns (uint256) {
        return 1e18; // always $1.00 — never updated, never checked
    }
}

/// @title DemoLending (VULNERABLE — educational demo)
/// @notice A minimal lending market: deposit an LP token as collateral, borrow
///         a stablecoin against it, up to `LTV_BPS` of the feed-valued
///         collateral. No interest, no liquidation — the demo isolates the
///         valuation bug.
contract DemoLending {
    MockToken public immutable collateralToken; // the "LP token"
    MockToken public immutable borrowToken; // the stablecoin lent out
    IPriceFeed public immutable feed;

    uint256 public constant LTV_BPS = 8_000; // 80%
    uint256 public constant BPS_DENOMINATOR = 10_000;

    mapping(address => uint256) public collateralOf;
    mapping(address => uint256) public debtOf;

    event CollateralDeposited(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);

    constructor(MockToken _collateral, MockToken _borrow, IPriceFeed _feed) {
        collateralToken = _collateral;
        borrowToken = _borrow;
        feed = _feed;
    }

    function depositCollateral(uint256 amount) external {
        require(amount > 0, "DemoLending: amount is zero");
        collateralToken.transferFrom(msg.sender, address(this), amount);
        collateralOf[msg.sender] += amount;
        emit CollateralDeposited(msg.sender, amount);
    }

    /// @notice Max borrow computed from the FEED price (hardcoded $1 here).
    function maxBorrow(address user) public view returns (uint256) {
        uint256 value = (collateralOf[user] * feed.price()) / 1e18;
        return (value * LTV_BPS) / BPS_DENOMINATOR;
    }

    function borrow(uint256 amount) external {
        require(amount <= maxBorrow(msg.sender), "DemoLending: exceeds borrow limit");
        debtOf[msg.sender] += amount;
        borrowToken.transfer(msg.sender, amount);
        emit Borrowed(msg.sender, amount);
    }

    /// @notice How much debt exceeds the safe limit when collateral is valued
    ///         at a given TRUE price (18 decimals). 0 == healthy.
    /// @dev Demo helper: shows the bad debt the hardcoded feed hides.
    function debtAboveSafeLimit(address user, uint256 truePrice) external view returns (uint256) {
        uint256 trueValue = (collateralOf[user] * truePrice) / 1e18;
        uint256 safeLimit = (trueValue * LTV_BPS) / BPS_DENOMINATOR;
        return debtOf[user] > safeLimit ? debtOf[user] - safeLimit : 0;
    }
}
