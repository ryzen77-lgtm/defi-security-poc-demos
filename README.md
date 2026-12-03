# DeFi Vulnerability Demos — Sanitized Foundry PoCs

Educational Foundry demos of three common DeFi vulnerability classes. Each demo
is a **minimal, synthetic** vulnerable contract, a Foundry test proving the
issue, and a fixed version with a test proving the fix.

## The three demos

| # | Class | Vulnerable | Fixed | What the PoC proves |
|---|-------|-----------|-------|---------------------|
| 1 | **Fee-window dodge** (renewal-fee avoidance) | `src/DemoEscrow.sol` | `src/fixed/FixedEscrow.sol` | A zero-amount `queueWithdrawal(0)` call shifts the exit window forever, so a 5 bps renewal fee is never charged. Test: `test/FeeWindowDodge.t.sol` |
| 2 | **Fixed-price feed overvaluation** (hardcoded $1 peg for an LP token) | `src/DemoLending.sol` | `src/fixed/FixedLending.sol` | Valuing LP collateral at a hardcoded $1.00 when its real price is $0.85 lets a borrower take $800,000 against $850,000 of real collateral — $120,000 of bad debt. Test: `test/FixedPriceFeed.t.sol` |
| 3 | **Oracle fallback returning zero** (oracle feed defects) | `src/DemoOracle.sol` | `src/fixed/FixedOracle.sol` | When the latest round is empty, the feed silently returns $0 and a healthy position (1,000 collateral vs 500 debt) is flagged liquidatable. Test: `test/OracleFallback.t.sol` |

## Run

```bash
forge install   # fetch forge-std (lib/ is gitignored)
forge test
```

Requires [Foundry](https://getfoundry.sh/). No network, no fork, no API keys —
all tests run locally against mock tokens.

## Disclaimer

- **All contracts are synthetic and written from scratch for education.**
  No live protocol, target, contract address, or real amount is named,
  referenced, or linked anywhere in this repo.
- The vulnerability *classes* shown here were inspired by real security
  research. The real findings themselves were responsibly disclosed to the
  affected programs through their official channels and are **NOT** included
  in this repo — no exploit details, no target names, no live data.
- Do not deploy these vulnerable contracts anywhere. They exist so reviewers
  can see the bug, see it proven, and see the fix — nothing more.
