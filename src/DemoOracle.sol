// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title DemoFeed (VULNERABLE — educational demo)
/// @notice A price feed with a primary round and a fallback. If the latest
///         round is empty (roundId == 0, e.g. the round was never posted or
///         was cleared), the feed silently falls back to a stored fallback
///         price — which is 0 because it was never initialized.
///
///         THE BUG: `getPrice()` returns 0 instead of reverting. Downstream
///         consumers treat 0 as a real price: collateral is suddenly worth
///         $0, so healthy positions look liquidatable and any logic dividing
///         or comparing against the price misbehaves.
///
///         Synthetic demo only; no live protocol, oracle, or asset is referenced.
contract DemoFeed {
    uint80 public latestRoundId;
    int256 public latestPrice; // 18 decimals, USD
    uint256 public latestUpdatedAt;
    int256 public fallbackPrice; // never initialized -> 0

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

    /// @dev VULNERABLE: empty round -> silently returns the (zero) fallback.
    function getPrice() external view returns (int256) {
        if (latestRoundId == 0) {
            return fallbackPrice; // 0 — accepted downstream as a real price
        }
        return latestPrice;
    }
}

/// @title PriceConsumer (VULNERABLE — educational demo)
/// @notice A downstream consumer that decides liquidations from the feed
///         price: a position is liquidatable when its collateral value falls
///         below its debt. It never validates the price it receives.
contract PriceConsumer {
    DemoFeed public immutable feed;

    constructor(DemoFeed _feed) {
        feed = _feed;
    }

    function collateralValue(uint256 collateralAmount) public view returns (uint256) {
        int256 price = feed.getPrice();
        if (price <= 0) return 0;
        return (collateralAmount * uint256(price)) / 1e18;
    }

    function isLiquidatable(uint256 collateralAmount, uint256 debt) external view returns (bool) {
        return collateralValue(collateralAmount) < debt;
    }
}
