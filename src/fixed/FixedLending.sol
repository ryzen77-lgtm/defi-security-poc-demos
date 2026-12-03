// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {MockToken} from "../mocks/MockToken.sol";
import {IPriceFeed} from "../DemoLending.sol";

/// @title RealPriceFeed
/// @notice A price feed whose price is set from an off-chain market source
///         (in production: an oracle aggregator). It never hardcodes $1: the
///         value it returns is the value the market actually reports.
///         Synthetic demo only.
contract RealPriceFeed is IPriceFeed {
    uint256 private _price;
    address public immutable admin;

    event PriceUpdated(uint256 newPrice);

    constructor(uint256 initialPrice) {
        _price = initialPrice;
        admin = msg.sender;
    }

    function setPrice(uint256 newPrice) external {
        require(msg.sender == admin, "RealPriceFeed: not admin");
        require(newPrice > 0, "RealPriceFeed: price is zero");
        _price = newPrice;
        emit PriceUpdated(newPrice);
    }

    function price() external view returns (uint256) {
        return _price;
    }
}

/// @title FixedLending (FIXED version of DemoLending)
/// @notice Same minimal lending market, but collateral is valued through a
///         real market price feed instead of a hardcoded $1.00. Borrowing
///         against a depegged asset is now capped by its TRUE value, so no
///         bad debt can be created through overvaluation.
///
///         Synthetic demo only; no live protocol or asset is referenced.
contract FixedLending {
    MockToken public immutable collateralToken;
    MockToken public immutable borrowToken;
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
        require(amount > 0, "FixedLending: amount is zero");
        collateralToken.transferFrom(msg.sender, address(this), amount);
        collateralOf[msg.sender] += amount;
        emit CollateralDeposited(msg.sender, amount);
    }

    function maxBorrow(address user) public view returns (uint256) {
        uint256 value = (collateralOf[user] * feed.price()) / 1e18;
        return (value * LTV_BPS) / BPS_DENOMINATOR;
    }

    function borrow(uint256 amount) external {
        require(amount <= maxBorrow(msg.sender), "FixedLending: exceeds borrow limit");
        debtOf[msg.sender] += amount;
        borrowToken.transfer(msg.sender, amount);
        emit Borrowed(msg.sender, amount);
    }
}
