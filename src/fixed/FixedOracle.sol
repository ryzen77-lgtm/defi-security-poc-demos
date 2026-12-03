// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title FixedFeed (FIXED version of DemoFeed)
/// @notice Same round-based feed, but `getPrice()` REVERTS instead of
///         returning a fallback value when there is no valid round:
///         empty round, non-positive price, or a never-posted round all
///         revert. A missing price is a hard failure, never a silent $0.
///
///         Synthetic demo only; no live protocol, oracle, or asset is referenced.
contract FixedFeed {
    uint80 public latestRoundId;
    int256 public latestPrice; // 18 decimals, USD
    uint256 public latestUpdatedAt;

    event RoundPosted(uint80 indexed roundId, int256 price);

    function postRound(uint80 roundId, int256 price) external {
        latestRoundId = roundId;
        latestPrice = price;
        latestUpdatedAt = block.timestamp;
        emit RoundPosted(roundId, price);
    }

    function clearRound() external {
        latestRoundId = 0;
        latestPrice = 0;
        latestUpdatedAt = 0;
    }

    /// @dev FIX: no valid round -> revert. Never return a silent zero.
    function getPrice() external view returns (int256) {
        require(latestRoundId != 0, "FixedFeed: no round data");
        require(latestPrice > 0, "FixedFeed: non-positive price");
        require(latestUpdatedAt != 0, "FixedFeed: round never posted");
        return latestPrice;
    }
}

/// @title FixedConsumer (FIXED version of PriceConsumer)
/// @notice Same liquidation check, but it reads through the fixed feed: a
///         missing price reverts the whole call instead of valuing collateral
///         at $0, and it additionally guards against a non-positive price.
///         No position can be wrongly liquidated on missing data.
contract FixedConsumer {
    FixedFeed public immutable feed;

    constructor(FixedFeed _feed) {
        feed = _feed;
    }

    function collateralValue(uint256 collateralAmount) public view returns (uint256) {
        int256 price = feed.getPrice(); // reverts when the feed has no data
        require(price > 0, "FixedConsumer: invalid price");
        return (collateralAmount * uint256(price)) / 1e18;
    }

    function isLiquidatable(uint256 collateralAmount, uint256 debt) external view returns (bool) {
        return collateralValue(collateralAmount) < debt;
    }
}
