// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {DemoFeed, PriceConsumer} from "../src/DemoOracle.sol";
import {FixedFeed, FixedConsumer} from "../src/fixed/FixedOracle.sol";

/// @title OracleFallback.t.sol
/// @notice PoC: a price feed that silently returns 0 when its latest round
///         is empty makes a healthy position look liquidatable — collateral
///         valued at $0 is always below any debt. The fixed feed reverts on
///         missing data instead, so no decision is ever taken on a $0 price.
contract OracleFallbackTest is Test {
    DemoFeed internal vulnFeed;
    PriceConsumer internal vulnConsumer;
    FixedFeed internal fixedFeed;
    FixedConsumer internal fixedConsumer;

    uint256 internal constant COLLATERAL = 1_000e18;
    uint256 internal constant DEBT = 500e18;

    function setUp() public {
        vulnFeed = new DemoFeed();
        vulnConsumer = new PriceConsumer(vulnFeed);
        fixedFeed = new FixedFeed();
        fixedConsumer = new FixedConsumer(fixedFeed);
    }

    function testZeroPriceLiquidatesHealthyPosition() public {
        // With a live $1.00 round, 1,000 collateral vs 500 debt is healthy.
        vulnFeed.postRound(1, 1e18);
        assertEq(vulnFeed.getPrice(), 1e18);
        assertFalse(vulnConsumer.isLiquidatable(COLLATERAL, DEBT));

        // The round goes empty. The feed silently falls back to 0...
        vulnFeed.clearRound();
        assertEq(vulnFeed.getPrice(), 0);

        // ...and the consumer now values the same collateral at $0, so the
        // perfectly healthy position is flagged liquidatable.
        assertTrue(vulnConsumer.isLiquidatable(COLLATERAL, DEBT));

        // A feed that never posted any round behaves the same way.
        DemoFeed fresh = new DemoFeed();
        assertEq(fresh.getPrice(), 0);
    }

    function testFixedFeedRevertsOnEmptyRound() public {
        // No round ever posted: reading the price reverts, it never yields 0.
        vm.expectRevert("FixedFeed: no round data");
        fixedFeed.getPrice();

        // The consumer call reverts too — no liquidation decision on no data.
        vm.expectRevert("FixedFeed: no round data");
        fixedConsumer.isLiquidatable(COLLATERAL, DEBT);

        // With a live $1.00 round, the healthy position is not liquidatable.
        fixedFeed.postRound(1, 1e18);
        assertEq(fixedFeed.getPrice(), 1e18);
        assertFalse(fixedConsumer.isLiquidatable(COLLATERAL, DEBT));

        // The round goes empty again: reverts, never $0.
        fixedFeed.clearRound();
        vm.expectRevert("FixedFeed: no round data");
        fixedConsumer.isLiquidatable(COLLATERAL, DEBT);

        // A posted round with a non-positive price also reverts.
        fixedFeed.postRound(2, 0);
        vm.expectRevert("FixedFeed: non-positive price");
        fixedFeed.getPrice();
    }
}
