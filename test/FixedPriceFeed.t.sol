// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {MockToken} from "../src/mocks/MockToken.sol";
import {DemoLending, FixedPriceFeed} from "../src/DemoLending.sol";
import {FixedLending, RealPriceFeed} from "../src/fixed/FixedLending.sol";

/// @title FixedPriceFeed.t.sol
/// @notice PoC: a lending market valuing LP collateral through a hardcoded
///         $1.00 feed lets a borrower take a loan the collateral cannot cover
///         once the real price is $0.85 — 120,000 of bad debt per 1,000,000
///         of collateral. The fixed market prices collateral at the real
///         market price, so the same borrow reverts.
contract FixedPriceFeedTest is Test {
    MockToken internal lp;
    MockToken internal usd;
    DemoLending internal vuln;
    FixedLending internal fixedLending;
    RealPriceFeed internal realFeed;

    address internal alice = address(0xA11CE);

    uint256 internal constant COLLATERAL = 1_000_000e18;
    uint256 internal constant TRUE_PRICE = 0.85e18; // real market price: $0.85

    function setUp() public {
        lp = new MockToken("Demo LP Token", "DLP");
        usd = new MockToken("Demo Stablecoin", "DUSD");

        vuln = new DemoLending(lp, usd, new FixedPriceFeed());
        realFeed = new RealPriceFeed(TRUE_PRICE);
        fixedLending = new FixedLending(lp, usd, realFeed);

        // Fund both markets so borrows can be paid out.
        usd.mint(address(vuln), 1_000_000e18);
        usd.mint(address(fixedLending), 1_000_000e18);

        lp.mint(alice, 2 * COLLATERAL);
        vm.startPrank(alice);
        lp.approve(address(vuln), type(uint256).max);
        lp.approve(address(fixedLending), type(uint256).max);
        vm.stopPrank();
    }

    function testOvervaluationCreatesBadDebt() public {
        vm.startPrank(alice);
        vuln.depositCollateral(COLLATERAL);

        // The hardcoded feed values 1,000,000 LP at $1,000,000, so the
        // market allows an $800,000 loan (80% LTV of the inflated value).
        assertEq(vuln.maxBorrow(alice), 800_000e18);
        vuln.borrow(800_000e18);
        vm.stopPrank();

        assertEq(vuln.debtOf(alice), 800_000e18);

        // At the TRUE price of $0.85 the collateral is only worth $850,000,
        // so the safe 80% limit is $680,000 — the loan is $120,000 over it.
        // That $120,000 is bad debt the market can never recover.
        assertEq(vuln.debtAboveSafeLimit(alice, TRUE_PRICE), 120_000e18);
    }

    function testFixedFeedCapsBorrowAtTrueValue() public {
        vm.startPrank(alice);
        fixedLending.depositCollateral(COLLATERAL);

        // The real feed values the same collateral at $850,000, so the
        // 80% limit is $680,000 — the $800,000 borrow is refused.
        assertEq(fixedLending.maxBorrow(alice), 680_000e18);
        vm.expectRevert("FixedLending: exceeds borrow limit");
        fixedLending.borrow(800_000e18);

        // Borrowing up to the true limit still works.
        fixedLending.borrow(680_000e18);
        vm.stopPrank();
        assertEq(fixedLending.debtOf(alice), 680_000e18);
    }
}
