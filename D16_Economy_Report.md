# D16 spawn pricing: economy re-run

25 Nov 2026 · run against `origin/main` @ `4fd140c` (scratch copy) · report only, no price or repo change

## Decision and correction (25 Nov 2026)

**The owner chose D2 prices** (D17).

**Correction:** every "D2 + bonus" figure below used the bonus chances from PR #166, which give ×8 only 25% at D2 levels. Before #166 it had 40%, and D17 restores that. The corrected D2 results with bonus spawns are:

| Value per kibble ×4 / ×8 | D14 L50 | D14 breaks | Orders-only breaks | Coin days L20 / L45 |
|---|---|---|---|---|
| 1.41 / 1.66 | **0.77** (was 0.88) | L35–60 (was L50–60) | L35–60 | 63.0 / 44.4 (was 67.5 / 46.6) |

So the statement below that B does better than C with bonus spawns is wrong: B does slightly worse. Results without bonus spawns are unchanged.

## Verdict

**Yes. ×8 is still worth closing: 8 kibble buys 128 kibble-worth of animal (16×).** Closing ×8 alone does not restore the difficulty curve, because ×4 is also a 2× discount.

## Price per tap

| Tap | Level | Kibble | Worth (2^tier) | Discount | With bonus spawns | Unlocks |
|---|---|---|---|---|---|---|
| ×1 | 1 | 1 | 1 | 1.00× | 1.00× | L1 |
| ×2 | 2 | 2 | 2 | 1.00× | 1.16× | L5 |
| ×4 | 4 | 4 | 8 | 2.00× | 2.82× | L10 |
| ×8 | 8 | 8 | 128 | 16.00× | 26.51× | L20 |

**D16's text needs correcting.** It says the exposure is "smaller than before". The code before D2 (`a36faed^`) was `tier = multiplier - 1`, `cost = multiplier`: tiers 0/1/3/7 for 1/2/4/8 kibble. D16 is the same at all four multipliers. D2's "tier-7" is the 0-based index, which is level 8.

## The existing model cannot see the change

`EconomySimulation.swift` never reads the spawn price. It assumes 1 kibble = 1 merge unit. All 88 `EconomyTests` pass on main, including the target-curve test, so a passing run says nothing about D16.

For this run a throwaway test priced each item at the cheapest tap whose output is not above the item's tier. With neutral prices it reproduces the real model's demand, recirculation and both ratios at every report level (2 harness tests, 0 failures with the report test). 90 tests ran in total, 0 failures.

## Kibble demand ÷ supply (D14, current rule)

Targets: under 0.70 to L30, 0.60–1.00 at L35–40, over 1.00 at L50, 1.00–1.35 at L55–60.

| Pricing | L10 | L20 | L30 | L35–40 | L50–60 |
|---|---|---|---|---|---|
| D2 neutral (model today) | 0.64 | 0.65 | 0.70* | 0.85 | 1.23 |
| **D16** | 0.38 | 0.40 | 0.43 | **0.30** | **0.31** |
| D16 + bonus spawns | 0.29 | 0.31 | 0.33 | 0.23 | 0.24 |
| D16 without ×8 | 0.38 | 0.40 | 0.43 | 0.50 | 0.70 |
| D16 without ×8, + bonus | 0.29 | 0.31 | 0.33 | 0.38 | 0.52 |
| D2 neutral + bonus | 0.46 | 0.47 | 0.51 | 0.61 | 0.88 |

\* The model itself already flags L30 under D14; this is not from D16.

- Under D16 there is no wall at any level. At L50 a player needs 233 of 745 daily kibble (neutral: 918).
- Up to L30, ×8 does nothing for orders: they ask for tier index 6 at most, and ×8 spawns tier 7. The drop there comes from ×4.
- The orders-only (D12) view, which the pinned test uses, agrees: 0.27 at L50, bands broken L35–60.
- If sub-object grants fall to 1/8 (tapping only at ×8), D16 is 0.38 at L50. Same conclusion.
- Separate gap: the model omits bonus spawns. With them, even neutral pricing misses the L50–60 wall (0.88).

## Coins: the larger effect

Selling has no tier limit, so from L20 any spare kibble can go through ×8. These sale figures count only the 70% of taps that drop an animal (bonus spawns added on top where stated), so the neutral rate is 1.93 coins per kibble, not 2.75.

Days to buy the whole map (291,900 coins), player at L20, filling orders and selling the spare kibble:

| Pricing | Coins per kibble sold | Days, no bonus | Days, with bonus |
|---|---|---|---|
| D2 neutral | 1.93 / 2.72 | 77.9 | 67.5 |
| **D16** | 30.8 / 51.0 | **17.1** | **9.8** |
| D16 without ×8 | 3.85 / 5.43 | 58.7 | 48.2 |

At L45 D16 gives 13.4 days (8.4 with bonus), against 50.5 under neutral. The target is 55–70 days. These rates are held constant from the level shown, so they compare pricings; they are not a real player's timeline.

Coins buy only map upgrades (the one `coins -=` in the app), so I found no coin-to-kibble loop. The damage is to map pace, and it extends to bought kibble.

## Limits

- **Best case for the player.** It assumes they always pick the cheapest multiplier and use all spare kibble. At ×8 that is about 93 taps a day.
- **Costs of ×8 not modelled:** XP is per tap (2), so spawn XP per kibble is 1/8; there are fewer merges; flat per-tap sub-object and currency drops fall to 1/8 per kibble (only the grant effect was bounded above).
- **Demand is capped** at the model's 8 order cycles a day. A player with spare kibble might complete more orders.
- **Not a play simulation.** It is the same flow model, with no board, timing or player behaviour.

## Seen in the code, not changed

- **High-Tier Drop and Hibernate** force tier index 2 whatever the multiplier. At ×4 that lowers tier 3 to 2; at ×8 the player pays 8 kibble and gets 4 worth instead of 128.
- **Bask** (turtle) halves the tap cost, so with that power ×8 is 32× and ×4 is 4× before bonus spawns.

## Options (none applied)

1. **Neutral on every multiplier** (D2's rule). The only tested pricing that keeps the pinned D12 bands, as the model stands without bonus spawns.
2. **Close ×8 only.** Fixes most of the coin problem (L20: 17 → 59 days), but L35–60 stays below target.
3. **Keep D16.** Accept no kibble wall and a much faster map for players who use ×8 to sell.

In-between prices are costed below.

## Alternative prices (second run)

Same method and same `main` commit. 91 tests, 0 failures. A third harness test confirms that neutral prices give the model's own coin projection.

"Level" is the item level (tier index + 1). "Passes orders-only bands" means the pinned D12 test's bands. "L50" is D14 demand ÷ supply, which must be above 1.00. Coin days = days to buy the map, filling orders and selling all spare kibble.

### Without bonus spawns (how the model is built today)

| Option: kibble → level for ×1/×2/×4/×8 | Discount ×4 / ×8 | L50 | Passes orders-only bands | Coin days L20 / L45 |
|---|---|---|---|---|
| A. D16: 1/2/4/8 → 1/2/4/8 | 2 / 16 | 0.31 | No | 17.1 / 13.4 |
| **B. D2: 1/2/4/8 → 1/2/3/4** | 1 / 1 | 1.23 | **Yes** | 77.9 / 50.5 |
| **C. D16 levels at full price: 1/2/8/128 → 1/2/4/8** | 1 / 1 | 1.23 | **Yes** | 77.9 / 50.5 |
| D. 1/2/4/32 → 1/2/4/8 | 2 / 4 | 0.48 | No | 43.6 / 32.3 |
| E. 1/2/4/64 → 1/2/4/8 | 2 / 2 | 0.70 | No | 58.7 / 42.3 |
| F. 1/2/4/128 → 1/2/4/8 | 2 / 1 | 0.70 | No | 58.7 / 42.3 |
| G. 1/2/8/64 → 1/2/4/8 | 1 / 2 | 0.79 | No | 68.8 / 44.1 |
| H. 1/2/4/8 → 1/2/4/5 | 2 / 2 | 0.70 | No | 58.7 / 42.3 |
| I. 1/2/4/8 → 1/2/3/5 | 1 / 2 | 0.81 | No | 62.2 / 44.4 |
| J. 1/2/11/212 → 1/2/4/8 | below 1 | 1.23 | Yes (same as C; nobody gains by using ×4 or ×8) | 77.9 / 50.5 |

**Sweep** (D16 levels, ×4 from 4 to 12 kibble, ×8 from 8 to 160, whole numbers):

- With ×4 at 4–7 kibble, no ×8 price passes the orders-only bands.
- With ×4 at 8 or more, ×8 must be at least **115** kibble (at most a 1.11× discount).
- Adding the L45 coin window (never sell: 40–75 days; sell 20%: 55–70) raises the minimum to **127**.

So there is no worthwhile in-between discount. Today's curve has little slack: 1.08 at L50 against a floor of 1.00.

### With bonus spawns counted

| Option | Value per kibble ×4 / ×8 | D14 L50 | D14 breaks | Orders-only breaks | Coin days L20 / L45 |
|---|---|---|---|---|---|
| A. D16 | 2.82 / 26.51 | 0.24 | L35–60 | L35–60 | 9.8 / 8.4 |
| B. D2 levels | 1.41 / 1.41 | 0.88 | L50–60 | L35–60 | 67.5 / 46.6 |
| C. Full price | 1.41 / 1.66 | 0.81 | L35–60 | L35–60 | 65.3 / 45.0 |
| E. 1/2/4/64 | 2.82 / 3.31 | 0.47 | L35–60 | L35–60 | 44.6 / 34.2 |
| J. 1/2/11/212 | 1.03 / 1.00 | 1.06 | **none** | L50–60 | 73.3 / 48.4 |

×2 stays at 1.16 in every row. B does better than C here because its ×8 item is low enough to get the 25% bonus chance, not 40%.

J is priced so that ×4 and ×8 roughly cancel their bonus. But **×8 at 212 kibble is above the 150 regen cap**, so regen alone could never fund a tap.

### The pinned coin test barely sees spawn price

Its L45 figures are 48.4 days never selling and 52.9 selling 20% under every discounted option tested without bonus (A, D–I), against 50.5 and 55.2 neutral. 52.9 is just under the 55–70 window. It does not count spare kibble sold through ×4 or ×8, which is where the large differences are.

### Recommendation

**B, the D2 prices,** if "kibble = multiplier" matters most. It keeps D16's tap costs of 1/2/4/8, passes the orders-only bands as the model stands, and was the game's pricing before PR #166. The cost: ×4 and ×8 give level 3 and 4 items, not 4 and 8, which drops D16's match with the reference games.

If keeping levels 1/2/4/8 matters more, it takes C: ×8 at 128 kibble, 85% of the 150 cap. I would not choose it.

Neither fixes the bonus-spawn gap. Add bonus spawns to the model as separate work, then retune the bonus chance or order tiers. I did not test either retune.

Any change would supersede D16 and needs your decision.
