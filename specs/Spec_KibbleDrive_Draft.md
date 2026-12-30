# PawSanctuary — Kibble Drive (paid activity-gated ladder)

**§6 steps 1, 2, 3a and 3's purchase half IMPLEMENTED 12 Sep 2026 — schema (§6a, which also corrects §5's `additiveDefaultsSinceV8` instruction), the `awardCarePoints` broadcast (§6b), event lifecycle (§6c, a step this §6 did not have), and IAP + TOCTOU + catch-up grant (§6d). §7's open questions 3, 4 and 5 resolved: accrue always, forfeit on close, catch-up grant. Step 3's claim half moved to step 4, which owns the ladder it needs. Not yet entered in the Alignment Plan's D1–D8 log.**

**Steps 4–7 status (corrected 10 Nov 2026; this header used to say "Steps 4–7 not started").** Step 4 done 8 Oct (§6e: `KibbleDriveLadder.swift`, `claimKibbleDriveRung(index:)`, `KibbleDriveLadderTests`). Step 5 deferred by owner decision C, 8 Oct (§6g); nothing built. Step 6 UI done 8 Oct (§6f tasks 6.1–6.3: `KibbleDrivePanelView.swift`, commits `6f18d89`, `20642d3`, `7ba0678`). Step 7 partly passed (§6h, run of 9 Oct): checklist steps 1–10 pass; step 11 (forfeit on close) passed on the Simulator 11 Nov 2026 with a patched save; the Medium-quest claim passed on the Simulator 30 Dec 2026 on a test Drive; still open is the real StoreKit purchase.

**Self-contained brief.** Assumes no prior conversation. Written cold 4 September 2026 from `Capture_Log.md`'s 4 Sep entry — three Tasty Travels recordings (`ScreenRecording_09-04-2026 10-51-52 / 10-53-16 / 10-54-47_1.MP4`, L105) of a **$4.99 "Charge Challenge"** the user purchased and played through. Catalogue rows in `Capture_Catalogue.md`; contact sheets in the run's outputs.

> **Naming.** The reference calls it "Charge Challenge." That name is unusable here twice over: `charges` is this codebase's producer-fuel vocabulary (`ProducerLevel.maxCharges`, `chargesRemaining`, `CellView.swift:498`), and "Challenge" is the daily-challenge vocabulary (`QuestCoordinator`). This spec calls it the **Kibble Drive** throughout — code, IAP product, player copy — the same rename discipline `Spec_Phase6b_Pass.md` §0 and `Spec_Phase6b_RewardLadder.md` §0 already applied. It sits as a deliberate sibling to the existing `Adoption Drive` event name (`EventSystem.swift:124`); different `EventDefinition`, same naming family.

---

## 0. Why this is not a reskin of anything already shipped

The reference feature is a **paid unlock over an activity-fed ladder**. The player pays $4.99, and that purchase does not deliver a reward — it makes a long ladder of energy rungs claimable, released against a currency the player then earns by playing over a 2d16h window. Headline banner: *"Earn up to 1800 ⚡!"*

Two shipped features are adjacent and neither covers it:

| Shipped | Advances on | Payment posture |
|---|---|---|
| `Spec_Phase6b_Pass.md` — Pass | Order-fulfilment tokens (`EventTokenRiderProvider`) | One purchase unlocks a **parallel paid lane**; the free lane pays regardless |
| `Spec_Phase6b_RewardLadder.md` — Reward Ladder (D8) | **Purchases only** — `advance(trackID:, by: 1)` per rung bought | Every rung is a separate purchase |
| **Kibble Drive (this spec)** | **Player activity** | **One purchase makes the whole ladder claimable; nothing pays without it** |

Pass is the closest structurally — an activity-driven `ProgressTrack` with a paid gate — but Pass's free lane still pays an unpaying player. The Kibble Drive has **no free lane at all**. That single difference is what makes it a distinct offer shape rather than a Pass content variant, and it is why it needs its own spec instead of a registry entry.

### The inversion, and why it is the fifth one

`Capture_Log.md` has catalogued this same inversion four times (27 Jul chain offer, 29 Jul Crazy Offer 1+4, 1 Aug Baker's Path, 22 Aug 1+1 Greek Fest): **pay to release rewards that are already visible on screen.** The Kibble Drive is the fifth, and the first where the release condition is **player effort rather than a padlock**. That is a materially better version of the inversion for a solo-developed game: it converts a purchase into retention rather than into a single dopamine hit, because the player must return across the whole window to realise what they bought.

---

## 1. The architecture worth taking: non-rivalrous multi-crediting

This is the part to actually build, and it is smaller than the feature it enables.

In the reference, one coin counter feeds the Kibble-Drive-equivalent ladder **and** the daily task score **and** the daily/weekly/monthly resetting event trackers, all at once. The coins are not consumed by the ladder — the ladder is one of several subscribers reading the same activity stream. That is what makes the offer's real incremental cost to the player $4.99 and nothing else: they were going to generate the currency anyway.

**PawSanctuary already has the chokepoints and is one broadcast short.** Care Points (`Spec_OrdersAndTasks_Draft.md` §4a, shipped `2f28a18`, schema v38) banks at exactly three sites:

| Chokepoint | Care Points | Source |
|---|---|---|
| `claimQuest` | 8 / 15 / 30 / 60 by difficulty | `AnimalSpecies.swift:1340` |
| Daily-challenge sweep | 25, via `applyQuestRewards` | `carePointsPerDailySweep`, `:1349` |
| Order claim (persistent + urgent) | 1 | `carePointsPerOrder`, `:1358` |

**Correction to this spec's own first draft — the seam already exists.** The first version of §1 proposed replacing "three direct writes" with a broadcast method. Reading the code rather than the §4a write-up: `awardCarePoints(_ amount: Int)` is already there (`MergeBoardViewModel.swift:3946`), already the sole funnel, already called from **five** sites (`:3146` daily sweep, `:3175` quest claim, `:3332` task claim, `:3454`/`:3480` persistent and urgent order claims). Its entire body is:

```swift
func awardCarePoints(_ amount: Int) {
    guard amount > 0 else { return }
    carePointsThisWeek += amount
}
```

So the destination is hardcoded *inside an existing chokepoint*, not scattered across call sites. **The architectural change is two lines in one method.** That is the whole of step 1 in §6, and it is why this feature is cheap: the expensive part was already built for Care Points and nobody noticed it generalised.

Today that single destination is `carePointsThisWeek` (`GameStore.swift:116`), against a Bronze 120 / Silver 320 / Gold 520 ladder sharing `checkWeeklyGoalReset`'s boundary.

**Proposed change — no new faucet, no new call sites.** Widen the existing method to credit every active subscriber:

1. `carePointsThisWeek` — the existing weekly bar, unchanged behaviour
2. The active Kibble Drive track, if one is running and purchased
3. Any future resetting tracker, at zero further cost

This is deliberately **not** a new currency and **not** a new earning site. The player's activity produces the same points it produces today; more things read them. `EconomySimulation`'s faucet model is untouched, which matters — §4a records that Care Points pay no kibble and no coins precisely so `miscKibblePerDay` stays honest. **The Kibble Drive breaks that rule and pays kibble; §4 below re-derives the faucet rather than waving it through.**

### The weekly-reset trap

`carePointsThisWeek` zeroes at the weekly boundary. A Drive window that straddles that boundary would zero its own ladder mid-event and destroy a purchase. **The Drive must therefore hold its own event-scoped accumulator**, fed by the same broadcast but reset on its own lifecycle — never by reading `carePointsThisWeek`. This is the single most likely implementation error in the whole feature and the reference's own design confirms the shape: its ladder counter is independent of the daily/weekly trackers it runs alongside.

---

## 2. Target shape

| Piece | Source | Job |
|---|---|---|
| Ladder storage | `ProgressTrack` / `TrackMilestone` (Phase 6a) | Reuse verbatim. `threshold` = Drive Points, `paidRewards` = that rung's kibble. **`freeRewards` empty on every rung** — there is no free lane |
| Progress driver | **New** — `awardCarePoints` broadcast (§1) | Credits `driveState.points` alongside `carePointsThisWeek` |
| Accumulator | **New** — `KibbleDriveState`, event-scoped | `points`, `claimedRungs: [Int]`, `purchased: Bool`, `eventID` |
| Scheduling | `EventDefinition` + `checkEventLifecycle()` | Calendar-scheduled, unlike Reward Ladder. Cadence per §5 |
| Purchase gate | `IAPProduct` (existing enum) | One new **non-consumable-per-event** product, §3.1 |
| Monetization gate | `isMonetizationUnlocked` (D7) | Reuse as-is. Do not invent a new condition |
| Surface | `TaskTrayView` tile + `EventPanelView` | Tray tile shows points/next rung; panel is the scrolling rung list |

### Behaviour, precisely

- Points accrue **whether or not the Drive is purchased.** The unpurchased player sees the ladder filling and every rung greyed with a price tag on the whole board. That visible-but-locked accumulation *is* the offer — same coercive posture D8 already adopted, applied to effort instead of a padlock.
- Purchase flips `purchased = true` and makes every already-passed rung immediately claimable. It grants nothing directly.
- Rungs are claimed by tapping, one at a time, each firing a kibble flight to the HUD. Do not auto-claim: the reference's serial tapping is the payoff moment and `Spec_BoardAnimation_Draft.md` §3's burst is already built to carry it.
- At window close, unclaimed rungs are **forfeit**. Points do not roll over.

---

## 3. The numbers, derived natively — not copied

The reference's "1800⚡ for $4.99" cannot be transplanted. Both titles regenerate energy at 1 per 2:00 against a cap of 100 (`kibbleRegenCap = 100`, `kibbleRegenSecs = 120`), so the *regen* scale matches exactly — but the **shelves do not**, and the shelf is what the offer has to be priced against.

### 3.1 What kibble actually costs in PawSanctuary today

`DogTagKibbleExchange` (`AnimalSpecies.swift:1508`) sells 100 kibble at a climbing daily ladder of **15 / 30 / 60 dog tags**, and — unlike the reference — **the last rung repeats forever** (`isAtFlatRate`). So there is no daily cap here; the marginal price of kibble is permanently 60 tags per 100.

Against the shelf the code itself nominates (`LiveOpsEngine.swift:670` cites `dogTagsMedium` — 60 tags for $2.99 = **20.1 tags/$**):

| Source | Kibble per $ |
|---|---|
| Exchange rung 1 (15 tags/100) | 134 |
| Exchange rung 2 (30 tags/100) | 67 |
| **Exchange rung 3+ — the marginal rate** | **33.5** |
| `energyLarge` IAP ($4.99 → 120 kibble + 40 tags + spawner + star5 pack) | 24 (kibble alone) |

The reference's Charge Challenge returns **3.0×** its own marginal shelf rate. Holding that multiple:

> **3.0 × 33.5 ≈ 100 kibble per dollar → ~500 kibble at $4.99.**

### 3.2 Points per day, computed from `EconomySimulation` — not estimated

The first draft of this spec guessed ~74 points/day by scaling Care Points Gold. That was wrong. Read off the model's own constants at the projection level (L45, `EconomySimulation.projectionLevel`):

| Source | Model constant | Points/day |
|---|---|---|
| Orders | `ordersPerDay` = (`slotCount` 5 + 1 urgent) × `orderCyclesPerDay` 8 = **48**, at `carePointsPerOrder` 1 | 48.0 |
| Daily sweep | `carePointsPerDailySweep` 25, on the 6-of-7 days assumed at `AnimalSpecies.swift:1469` | 21.4 |
| Quests | `questClaimsPerDay` 2.0 at the mixed easy/medium/hard average (8+15+30)/3 = 17.7 | 35.3 |
| **Total** | | **≈ 105 / day** |

Cross-check: 105 × 7 = 735/week against Care Points Gold at 520 — Gold lands around day 5, and two days yields 210, well short. That satisfies both properties `CarePointsTests` asserts, so this figure is consistent with the shipped tuning rather than a competing estimate.

### 3.3 Proposed ladder

**Window: 3 days.** At 105/day an engaged player banks ~315. Top rung set at **300** — clearable by an engaged player with about half a day of slack, comfortably out of reach for a casual one.

15 rungs, arithmetic-ramp thresholds (the reference's mid-ladder steps grow +3000/+3500/+4000/+4500 — a ramp, not a geometric curve), denominated in Drive Points:

| Rung | Threshold | Reward |
|---|---|---|
| 1 | 10 | 30 kibble |
| 2 | 22 | 30 |
| 3 | 35 | 30 |
| 4 | 50 | 30 |
| 5 | 66 | 30 |
| 6 | 83 | 30 |
| 7 | 102 | 40 |
| 8 | 122 | 40 |
| 9 | 144 | 40 |
| 10 | 167 | 40 kibble **+ star4 card pack** |
| 11 | 191 | 40 |
| 12 | 216 | 40 |
| 13 | 243 | 40 |
| 14 | 271 | 40 |
| 15 | **300** | 40 kibble **+ star5 card pack** |

**Total: 540 kibble + 2 card packs.** Headline copy: *"Earn up to 540 Kibble!"*

540 / $4.99 = **108 kibble/$**, or **3.2× the marginal exchange rate** — deliberately within rounding of the reference's 3.0×. The card packs at rungs 10 and 15 mirror the reference, whose claim sequence contained a card-pack reveal, so "540 kibble" is the headline rather than the whole payout.

### 3.4 RESOLVED — reposition `energyLarge`

**Decided 4 September 2026.** The `energyLarge` collision (also $4.99, 120 kibble) is resolved by repositioning the pack, not by repricing the Drive. The Drive keeps $4.99 and owns the volume tier.

The comparison only bites because the pack family is **kibble-led by name and by content** — "Energy Packs," kibble listed first in every `EnergyPackContents`. That framing invites a kibble-per-dollar comparison the pack cannot win against a three-day grind, and never could.

**Proposed reposition — gear-led upper tier.** Leave `energySmall`/`energyMedium` alone: they are impulse relief at the wall, they are bought for the kibble, and at $0.99/$2.99 they do not sit against the Drive. Shift the two upper SKUs so kibble is the garnish rather than the headline:

| SKU | Today | Proposed |
|---|---|---|
| `energyLarge` $4.99 | 120 kibble · 40 tags · 1 `fosterHome` · star5 | 60 kibble · **70 tags** · **2 `fosterHome`** · star5 |
| `energyXL` $9.99 | 250 kibble · 80 tags · 2 `fosterHome` · star6 | 120 kibble · **150 tags** · **3 `fosterHome`** · star6 |

Tags are the lever: at `dogTagsMedium`'s 20.1 tags/$ shelf, 70 tags is $3.48 of headline value on its own, and tags convert to kibble through `DogTagKibbleExchange` anyway — so a player who *wants* kibble can still get there, just at their own choice of exchange rung. The pack stops being a worse kibble deal and starts being a different purchase.

**Two consequences to accept going in.** `energyLarge` is presumably carrying revenue today, and changing the contents of a live SKU changes its conversion in ways this spec cannot predict — this is a revenue experiment, not a content edit. And more tags in circulation means more `DogTagKibbleExchange` volume, which is a kibble faucet by another route; §3.6's accounting should cover both.

### 3.5 RESOLVED — the ratio is safe, by roughly 4×

The Drive pays 540 kibble against 300 points: **1.80 kibble per Drive Point.**

Against what a point *costs* the player. In steady state a player spends essentially their whole daily supply, and `dailySupply(level: 45)` = `regenPerDayAtCap150` 570 + ads (`maxDailyAdWatches` 4 × `adKibbleReward` 25) 100 + `miscKibblePerDay` 75 = **745 kibble/day**, against §3.2's 105 points/day:

> **745 ÷ 105 = 7.1 kibble spent per Drive Point earned, against 1.80 paid back.**
>
> **Margin of safety ≈ 3.9×. The Drive is not a net kibble source and cannot be looped.**

Checked at the tight end too — at L10 (`slotCount` 4, so 40 orders/day → 96.7 points/day, supply still 745) the figure is 7.7, slightly *safer*, and D7's `isMonetizationUnlocked` gate means lower levels never see the feature anyway. The ratio is not level-sensitive in a way that threatens it.

**Supply impact.** 540 kibble over a 3-day window is 180/day, **+24% of daily supply for purchasers during the window** — visible, which is the point of buying it. Amortised over the ~4-week cadence in §4 it is 19/day, **+2.6%**. Both are within tolerance; the cadence is what keeps the second number small, which is §4's whole argument.

**The one leak worth naming.** This holds because nearly every point source is downstream of spending kibble. The exception is any quest goal completable *without* play — a pure "log in N days" goal pays 8–60 points for zero kibble. At `questClaimsPerDay` 2.0 that is a small share, but if login-only goals ever become a large fraction of the quest pool, this calculation degrades. Worth an assertion in the eventual test rather than a comment.

### 3.6 Faucet accounting

`EconomySimulation.dailySupply` models kibble as a fixed `miscKibblePerDay` covering "login bonus, Loyalty Club, quests, daily challenges, weekly goals." A Drive paying 540 kibble over 3 days is **180 kibble/day for the duration**, to purchasers only, on a ~4-week cadence. That is a large, spiky, purchase-conditional inflow that `miscKibblePerDay` does not represent.

It should be modelled as its own term — a purchaser-only supply line with a duty cycle — not folded into `miscKibblePerDay`, whose whole value is that it is a flat baseline. **`Phase2_Economy_Model.xlsx` is untouched by this spec; this is a proposed addition for the design authority.**

---

## 4. Cadence and D5

The user's observation on the reference is that the event runs **every 2–3 weeks, not weekly** — recorded as his read, not measured from a single capture.

D5 fixed a 3-event live-ops budget. The Kibble Drive should **not** consume one of those slots on a weekly basis. Proposed: a ~4-week cadence, scheduled in the existing 90-day rolling calendar (`Spec_Phase6c_Calendar.md`), running concurrently with whatever else is live — which `Spec_Phase6c_ConcurrentEvents.md` already made possible and which the reference does aggressively (`Spec_ParallelBoardReview_Draft.md` §2.5 records 3+ concurrent event surfaces).

Rarity is doing real work here. At a 4-week cadence the Drive is an occasion; weekly it becomes the kibble economy, and §3.5's ratio stops being a safety margin and starts being the game.

---

## 5. Schema and migration

New persisted shape → version bump, migration, and a `PersistenceTests.swift` test, per working rule 4.

```swift
struct KibbleDriveState: Codable, Equatable {
    var eventID: String
    var points: Int = 0
    var claimedRungs: [Int] = []
    var purchased: Bool = false
}
```

Held as `var kibbleDrive: KibbleDriveState?` on `GameState` — `nil` when no Drive is scheduled. Additive-optional, so it should ride `additiveDefaultsSinceV8` the way `carePointsThisWeek` did at v37→v38 (`GameStore.swift:656`) rather than needing a bespoke migrator.

New IAP product, following the `eventPass` precedent (`AnimalSpecies.swift:1081`) — per-event, one-time, reward resolved from the registry at claim time rather than a static amount on the product:

```swift
case kibbleDrive = "com.pawsanctuary.kibbledrive"
```

**Time-of-check/time-of-use.** `Spec_Phase6b_Pass.md` §3.3's `pendingEventPassEventID` fix applies verbatim: a purchase that resolves after the Drive's window closes must not credit the next Drive. Follow that pattern rather than re-deriving it.

---

## 6. Landing order

Not atomic. Separate commits, verify each on screen, stop if one resists.

1. **`KibbleDriveState` + schema bump + migration test.** No UI, no behaviour. (§1's broadcast seam already exists — `awardCarePoints` needs widening, not building, and that lands in step 2 alongside the thing it feeds rather than as a no-op commit of its own.)
2. **Second subscriber.** Widen `awardCarePoints` to credit the Drive accumulator alongside `carePointsThisWeek`. Existing `CarePointsTests` must stay green untouched — that is the proof the weekly bar is unaffected. Test the weekly-reset independence explicitly; §1's trap is the thing most likely to be got wrong.
3a. **Event lifecycle** — registry, schedule, creation on window open, teardown on close. **Inserted 12 Sep 2026; this list originally went straight from 2 to 3.** Nothing created a `KibbleDriveState`, so step 2 shipped a field only tests could populate and step 6's tile would have had nothing to render. Kept separate from step 3 because purchase logic and lifecycle fail differently. See §6c.
3. **IAP + purchase/claim logic**, `eventPass` pattern, including the TOCTOU guard.
4. **Registry content** — §3.3's ladder, with a test asserting §3.5's ratio holds against `EconomySimulation` so a later retune of `carePointsPerOrder` or `orderCyclesPerDay` fails loudly instead of silently opening the faucet. **Now also carries step 3's claim half** (12 Sep 2026, §6d): claiming a rung needs rungs, so a claim path written before the ladder exists cannot be verified against anything.
5. **`energyLarge`/`energyXL` reposition** (§3.4) — separable from the rest and separately revertible, which matters because it is a live-revenue change.
6. **UI** — tray tile, then the panel rung list.
7. **On-screen acceptance** — purchase, earn past a rung, claim it, watch kibble land.

---

### 6a. Step 1 IMPLEMENTED (12 Sep 2026) — schema only

`KibbleDriveState` + `GameState.kibbleDrive` + schema **v41 → v42** + migration + three `PersistenceTests` cases. New file `PawSanctuary/KibbleDrive.swift`; the project uses `PBXFileSystemSynchronizedRootGroup` (`objectVersion 77`), so it needed no `project.pbxproj` edit. **No UI, no view-model change, no behaviour.** `awardCarePoints` is untouched — §6 deliberately puts that in step 2 alongside the thing it feeds rather than landing a no-op commit of its own.

**One correction to §5, found by reading the code rather than trusting this spec.** §5 says the field "should ride `additiveDefaultsSinceV8` the way `carePointsThisWeek` did at v37→v38." That is wrong: `carePointsThisWeek` is a **non-Optional `Int`**, which is *why* it needed an entry — `GameStore.swift`'s own v38 history note says so ("both are non-Optional, so they need `additiveDefaultsSinceV8` entries or older saves fail to decode"). An Optional decodes to `nil` on its own. The correct precedent is `parallelBoardState` at v36, whose declaration states the rule directly: *"Optional, so no `additiveDefaultsSinceV8` entry is needed."* Built that way — the v41 dispatch entry injects no defaults, matching v35's.

**Schema was at v41, not the v39 this spec was written against.** Two versions landed between 4 and 11 Sep (v40 daily hand-in tasks, v41 `playtestMetrics`). Neither had been added to `GameStore`'s version-history doc comment, which left it ending at v39 while `currentVersion` read 41. Both entries were reconstructed from the dispatch table and `Spec_DailyHandInTasks.md` and written in alongside v42's, rather than leaving the history jumping v39 → v42. Flagged in the commit as incidental, not silent.

**Every line number this spec cites had drifted** — `awardCarePoints` is at `MergeBoardViewModel.swift:4018`, not `:3946`, and its five call sites are at `:3212`/`:3241`/`:3402`/`:3526`/`:3552`, not `:3146`/`:3175`/`:3332`/`:3454`/`:3480`. The structure §1 describes is otherwise exactly as recorded: one method, five callers, one hardcoded destination. Step 2 remains a two-line widening.

**Tests — three, not one.** The migration case (`testV41toV42MigrationLeavesKibbleDriveNil`) and a round-trip follow the v35→v36 and v38→v39 shapes verbatim. The third, `testKibbleDrivePointsArePersistedIndependentlyOfTheWeeklyCarePointBar`, pins §1's weekly-reset trap at the only level this step can reach it: that the Drive's points are a field of their own and not an alias of `carePointsThisWeek`, so a weekly reset cannot reach the ladder. Nothing writes either field yet, so it asserts the *shape* — step 2 is where it becomes behavioural, and the assertion is there now so that step starts against a standing guard rather than adding its own.

**Verified on screen, on a real migration rather than a synthetic one.** The Simulator's live save was genuinely at v41, so installing the new build migrated it in place: version 41 → 42, `kibbleDrive` absent from the JSON (Optional `nil` encodes as omitted, as intended), board intact at 63 occupied cells, kibble and coins unchanged, and **84 of 88 top-level keys byte-identical** — the four that moved are ordinary live-state churn (`lastActiveDate`, `parallelBoardState` ticking on the still-active Second Chances event, `urgentOrderCooldownRemaining`, `version`). The save was backed up first. Then played: dragged two Level 1 pups into a Level 2, which flipped the Easy daily task 0/1 → 1/1 with its Claim button, filled Medium's second line, and advanced the row-unlock bar from "2 levels away" to "1" — so the migrated save is not merely loadable but fully playable, which is working rule 2's actual bar. 588/588 tests green (585 + 3).

**Still ahead:** steps 2–7, one per session. Step 2 (widen `awardCarePoints`) is the one carrying §1's trap, and §7's four open questions — unpurchased accrual, forfeit-on-close, refund exposure, and the reference's unexplained "Challenges complete!" banner — are all still Tim's to decide. §3.4's `energyLarge` reposition remains unwritten and is a live-SKU revenue change, separable on purpose.

### 6b. Step 2 IMPLEMENTED (12 Sep 2026) — the second subscriber

`awardCarePoints` widened, `MergeBoardViewModel.kibbleDrive` added and wired through capture/load/fresh-reset, `KibbleDriveTests.swift` added (10 tests). No UI, no IAP, no registry content. 598/598 green.

**§1's claim held exactly.** The broadcast seam was already there — one method, five callers, one hardcoded destination — so this is the two-line widening §1 predicted, not new plumbing:

```swift
func awardCarePoints(_ amount: Int) {
    guard amount > 0 else { return }
    carePointsThisWeek += amount
    kibbleDrive?.points += amount      // added
}
```

The rest of the diff is the view-model's own state wiring (`captureState` / `apply` / `resetToFreshGame`), which §1 did not mention because it was describing the seam rather than the field behind it.

**§7's open question 3 is resolved: accrue always.** Decided by Tim, 12 Sep 2026. An unpurchased player accrues points and watches the ladder fill with every rung locked — the D8 coercive posture §2 proposed. Gating accrual on `purchased` was rejected for the reason §2 already gives (the visible-but-locked accumulation *is* the offer) plus one §2 does not: it would make a late buyer structurally unable to finish, which is §7's open question 5 made worse rather than better. Two tests pin it, including one asserting a purchased and an unpurchased Drive accrue at an identical rate — purchase releases rungs, it does not change the rate points arrive at.

**The weekly-reset trap is now guarded three ways**, because §1 calls it the most likely error in the feature and a doc comment alone does not fail a build:
1. A comment sits in `checkWeeklyGoalReset` **at the exact line someone would add `kibbleDrive = nil` to**, saying why it must not go there and naming the test that catches it.
2. `testAWeeklyResetZeroesTheCareBarButLeavesTheDriveLadderStanding` drives the real boundary check (by backdating `lastWeeklyGoalReset` a fortnight, no injectable date needed) and asserts the bar zeroes while the ladder stands.
3. `testTheDriveKeepsAccruingNormallyAfterAWeeklyReset` covers the follow-on — the ladder must keep accumulating *through* the boundary, not merely survive it.

Step 1's structural test on the same trap is now the weakest of the set and is deliberately left in place: it fails earlier, at the persisted shape, if the two fields are ever conflated.

**Non-rivalrousness is asserted, not just described.** `testAddingTheDriveDoesNotReduceWhatTheWeeklyBarReceives` runs identical award sequences against a view model with a Drive and one without, and requires the weekly bar to land on the same total. That is the property §1 is actually about, and it would survive a future refactor that accidentally made the Drive consume from the bar rather than copy.

**One deliberate non-guard.** Accrual is not window-checked in the chokepoint. `kibbleDrive` being non-nil *is* the "a Drive is running" signal, and scoping state to a live event belongs to the event lifecycle — which must clear or replace the field at the window boundary. A second, redundant window test here would let the two disagree. Recorded in the method's doc comment so whichever step adds lifecycle upholds the invariant rather than discovering it.

**Tests live in a new `KibbleDriveTests.swift`, and `CarePointsTests` is untouched** — §6 step 2 asks for exactly that, and the existing suite passing unmodified is the proof the weekly bar's behaviour did not change.

**Verified on screen, through the production chokepoint.** Nothing creates a Drive in the app yet, so a `kibbleDrive` was seeded directly into the Simulator's live v42 save and the app relaunched. Claiming the Easy daily task — the real `claimDailyTask` path, not a test harness — moved `carePointsThisWeek` **1 → 9** and `kibbleDrive.points` **0 → 8** in the same action: the same +8 copied to both, not split between them, with `purchased` staying `false` the whole time. Coins 0 → 159 confirm the claim genuinely fired rather than the numbers being written by something else. The seeded state was then removed and the app relaunched clean, so no manufactured Drive is left in the save — a state that looks like production but is not is exactly how a past session manufactured what read as a migration bug.

**Still ahead:** steps 3–7. §7's questions 4 (forfeit on close), 5 (refund exposure) and 6 (the reference's unexplained "Challenges complete!" banner) are open, and 5 is now slightly sharper, since accrue-always means a late buyer's grievance is about the window they had, not about points they never earned.

### 6c. Step 3a IMPLEMENTED (12 Sep 2026) — event lifecycle and forfeit on close

**3a is a step this §6 did not have.** The landing order went from the accumulator (step 2) straight to IAP (step 3), but nothing ever *created* a `KibbleDriveState`: step 2 shipped a field only tests could populate, and step 6's tray tile would have had nothing to render. Inserted as 3a rather than folded into step 3, because purchase logic and lifecycle fail differently and a combined commit would not have been separately revertible.

New `KibbleDriveEvents.swift` (`KibbleDriveEventDefinition` + `KibbleDriveRegistry`) and a third block in `checkEventLifecycle`, mirroring the Parallel Board's shape for the reason `ParallelBoardEvents.swift` gives: a Drive never participates in the rider-provider bookkeeping that registry does for ordinary events, so folding it into `EventRegistry.allEvents` would mean teaching every consumer of `activeEvents` to skip it. Same **launch-only posture** as both blocks above it — a Drive that ends while the app is open is torn down on the next launch, not by a mid-session poll. 608/608 green.

**§7's open question 4 is resolved: forfeit on close.** Decided by Tim, 12 Sep 2026. When the window closes the state is dropped outright — unclaimed rungs are lost, points do not roll over. Worth being explicit that this is the **opposite** posture to the Reward Ladder, which deliberately never expires (`Spec_Phase6b_RewardLadder.md` §0). The two differ because the Ladder sells rungs directly where the Drive sells *a window in which to earn them*, and a window that does not close is not a window. That is a deliberate divergence, recorded here so the next reader does not "fix" one to match the other.

Forfeit also turns out to carry its weight structurally: because state never survives the gap between two Drives, the `eventID` comparison that decides whether to create a fresh `KibbleDriveState` is *sufficient* rather than merely convenient. Stale points cannot leak into a later Drive, and two tests pin exactly that.

**The schedule lands here, the ladder does not.** A Drive needs a window before its lifecycle can be written or watched, so 3a carries §4's cadence — 3-day windows 28 days apart — and step 4 still owns §3.3's rung table. Two judgement calls in it that are Tim's to overturn cheaply:

1. **The first window is live on the day this was written** (2026-09-11 → 09-14), so lifecycle could be verified on screen rather than only against an injected date. Exactly the choice `Spec_Phase6b_ParallelBoard.md` §5 made for `second_chances_20260911`, which `ParallelBoardEvents.swift` records doing double duty as both the screen-verification event and Season 1's real content. It is the one date here chosen for testability rather than for the calendar.
2. **It therefore overlaps that Second Chances window exactly.** Allowed — §4 expects concurrency and `Spec_ParallelBoardReview_Draft.md` §2.5 records the reference running 3+ surfaces at once — but worth a deliberate look in step 4.

**A rule I invented and then removed, recorded because it nearly shipped.** The first draft of this file asserted that a Drive window must never overlap a Parallel Board one, on the reasoning that two premium offers landing on the same days compete for a single purchase with no upside. That is a plausible commercial instinct; it is also **not in this spec and contradicts §4**, and I had written it as a *test* — so a schedule written to the spec failed against an unsourced rule masquerading as a requirement. The rule is gone and the test now asserts the permission instead of the prohibition. If the instinct is right it belongs in the spec first, decided rather than smuggled in through a test.

**Two of step 2's tests were superseded and are documented in place rather than deleted quietly.** `testDrivePointsSurviveAForceQuitAndRelaunch` and `testNoDriveRoundTripsAsNoDrive` seeded a `kibbleDrive` whose `eventID` was not in the registry and asserted it survived `loadGame()`. Once lifecycle exists that is *impossible by construction* — `checkEventLifecycle` is the sole author of the field, and a Drive with an unscheduled ID not surviving a load is precisely the stale-state leak forfeit-on-close exists to prevent. Their real coverage moved to `KibbleDriveLifecycleTests`, against genuine registry events and fixed dates. A note sits where they were, because "a test disappeared" and "a test was superseded" look identical in a diff.

**`KibbleDriveLifecycleTests.swift`, 12 tests, every date fixed and permanent** — taken from the registry's own schedule, never from `Date()`. Lifecycle tests that read wall-clock time rot the moment the window they depended on closes; `TODO.md`'s resolved test-rot entry is that exact failure demonstrated on the Parallel Board's equivalent. Coverage: window length and cadence (§4's rarity argument as an assertion, so a later retune that tightens spacing fails loudly rather than quietly opening the faucet), distinct IDs, creation, teardown, forfeit, no-leak-into-the-next-Drive, mid-window relaunch, and one end-to-end case that crosses the weekly boundary *inside* a live window — which exercises §1's trap in its real production order, since `loadGame` runs `checkWeeklyGoalReset()` before `checkEventLifecycle`. Step 2 could not reach that ordering.

**Verified on screen, and this time nothing was seeded.** The first window being live meant the app created the Drive itself: a launch against the real save wrote `kibbleDrive = {eventID: "kibble_drive_20260911", points: 0, purchased: false}` where the field had been absent. Then ordinary play — spawning pups from the Antique Dog House and merging them, which fulfils orders — moved `carePointsThisWeek` **9 → 11** and `kibbleDrive.points` **0 → 2** together, the same +2 to both, into a Drive no test harness had touched. `purchased` stayed `false`, so accrue-always holds against lifecycle-created state and not just seeded state. The Drive left in the save is genuine production content, so unlike step 2's check there was nothing to clean up.

**Not verifiable on screen: forfeit on close.** It needs the clock past 2026-09-14, and iOS Simulators expose no date override — `TODO.md` records that being run to ground definitively, Settings and `simctl` both. It is covered by four fixed-date tests instead, and is the one behaviour in 3a that has been proven only in test.

**Still ahead:** steps 3 (IAP + purchase/claim, with §5's TOCTOU guard), 4 (the ladder), 5 (`energyLarge` reposition), 6 (UI), 7 (acceptance). §7's questions 5 and 6 remain open. Note forfeit-on-close sharpens question 5 rather than settling it: a player buying late now loses both the window and anything unclaimed at close, which is the strongest form of the grievance that question names.

### 6d. Step 3 (purchase half) IMPLEMENTED (12 Sep 2026) — IAP, TOCTOU guard, catch-up grant

`IAPProduct.kibbleDrive`, `pendingKibbleDriveEventID`, `applyKibbleDrivePurchase`, `kibbleDriveCatchUpGrant`, two tuning constants, a `#if DEBUG` purchase seam, and `KibbleDrivePurchaseTests` (13 tests). 621/621 green.

**Step 3's claim half is deliberately not here.** Claiming a rung needs rungs, and §3.3's table is step 4 — a claim path with no ladder to validate against cannot be verified, which is the trap `Spec_TaskTrayRedesign_Draft.md` recorded when its own 6.2/6.3 split produced "a tile primitive with nothing mounting it, and a container with nothing in it." Claim moves to sit with the content it needs. Purchase stands alone cleanly because the purchase flip and the grant are complete behaviours on their own.

**§7's open question 5 is resolved: a late-purchase catch-up grant**, chosen by Tim over the hard-stop-on-late-sales alternative.

**A finding that changed the size of the problem, worth recording before the design.** §7 framed the grievance — "a player who buys on day 3 of 3 and clears two rungs" — *before* §7's own question 3 was answered. Under accrue-always (§6b) a late buyer keeps every point earned since the window opened, so what a late purchase costs is remaining **earning time**, not progress. A day-3 buyer who has been playing sits near 210 of the 300 target with a day left and can still finish. The residual exposure is only a player who barely played early and buys late — who has the weakest claim of anyone.

**The grant is therefore self-limiting, and that is not a refinement — it is the whole design.** The obvious implementation, topping a late buyer up to par, is unsafe: granted points cost the buyer no kibble while paying **1.80 each** (§3.3's 540 kibble over a 300-point ladder), so an inactive day-3 buyer would be handed the entire ladder — 540 kibble for $4.99 and no play at all. Keying the cap to the points the buyer **banked themselves** removes the exploit at the root rather than patching it:

- banked 0 → grant 0. Nothing was lost, so nothing is owed.
- banked at or above par → grant 0. No shortfall to close.
- banked mid-window → topped up, by at most half again of their own work.

`grant = min(par − banked, banked × kibbleDriveCatchUpCap)` with `kibbleDrivePointsPerDay` = 105 (§3.2's figure, from `EconomySimulation`, not the spec's discarded first-draft guess of 74) and `kibbleDriveCatchUpCap` = 0.5.

**§3.5's margin was re-derived against the grant rather than assumed to survive it.** Worst case a buyer converts P banked points into 1.5P. Against §3.5's measured 7.1 kibble spent per point earned and 1.80 paid back, the margin of safety moves **3.9× → 2.6×** — thinner, still comfortably not a net kibble source, so the Drive remains unloopable. `testTheWorstCaseGrantLeavesTheDriveANetKibbleSink` asserts that bound directly, so a later retune of the cap fails loudly instead of quietly opening the faucet.

**The TOCTOU guard is stricter than `eventPass`'s, on purpose.** `pendingKibbleDriveEventID` follows §5's inherited pattern, but where `applyPurchase`'s `eventPass` branch falls back to `activeEvents.first?.id` for a grant with no matching tap, this one **refuses outright** when the captured ID no longer matches the running Drive. A three-day window that forfeits on close (§6c) makes the gap bite harder: guessing wrong does not mean a missed unlock, it means unlocking a Drive the player never bought, on someone else's event, unrecoverably. Being charged with nothing unlocked is bad; §7's question 5 already names the missing refund path, and that is the lesser of the two. Also idempotent — a transaction StoreKit redelivers through `listenForTransactions()` after a relaunch must not run the grant twice.

**Verified on screen, with the purchase driven through a `#if DEBUG` seam rather than StoreKit.** A `simctl`-installed build has no StoreKit configuration attached, which is the same gap `TODO.md` records still open for Reward Ladder rung 1 and which needs a real Xcode Run to close. A temporary DEBUG button sits in the HUD slot beside the existing monetization toggle — justified the same way that one was, as otherwise the grant has no reachable surface at all until step 6 builds the panel.

With the live Drive seeded to a plausible mid-window 40 points, 1.54 days into the window (par 161.6), one tap moved it to **60 points with `purchased: true`** — a grant of exactly 20, which is half of 40 rather than the 121-point shortfall, so the cap bound rather than the shortfall. The button then **disappeared on its own**, being gated on an unpurchased Drive. The save was restored from a backup afterwards, so no purchased-but-never-bought Drive is left behind.

**What this does not verify:** StoreKit itself — `grantIfNew`, `tx.finish()`, the transaction listener, and the real product identifier all remain unexercised, and the TOCTOU guard is proven only in test, since reproducing a purchase sheet straddling a window boundary needs both StoreKit and a clock the Simulator does not offer. This belongs with the outstanding Reward Ladder StoreKit check rather than counting as done.

**Still ahead:** step 4 (the §3.3 ladder, now carrying step 3's claim half with it), 5 (`energyLarge` reposition), 6 (UI, which retires the DEBUG button), 7 (acceptance). §7's question 6 — the reference's unexplained "Challenges complete!" banner — is the last one open.

### 6e. Step 4 IMPLEMENTED (8 Oct 2026) — the ladder, and step 3's claim half

`KibbleDriveLadder.swift` (§3.3's 15 rungs as `TrackMilestone`s, `freeRewards` empty), `claimKibbleDriveRung(index:)` and `kibbleDriveClaimableRungs` on the view model, and `KibbleDriveLadderTests`. Claiming marks the rung claimed before paying, goes through the existing `applyRewards`, and pays raw kibble with no Pass bonus, since §3.5's margin is computed against the listed 540. Card packs land in `pendingCardPacks`.

**§3.5's ratio is asserted from the model, not from the spec's figures.** The test rebuilds points/day from `ordersPerDay`, `carePointsPerOrder`, `carePointsPerDailySweep`, `questClaimsPerDay` and `carePoints(forQuest:)`, checks it against `kibbleDrivePointsPerDay` (so a Care Points retune forces a re-derivation), then requires the margin above 3.0 and above 2.0 after the worst-case catch-up grant.

**Not done:** §3.5's "worth an assertion" about login-only quest goals. `QuestGoal` has no login-only case today, so there is nothing to assert against; it needs adding if one is ever introduced. **Written without a Swift toolchain** (CI is the first compile); no on-screen check, since there is no UI until step 6. Steps 5–7 not started.

### 6f. Step 6 design pass (8 Oct 2026) — tray tile and panel. Design only, no code

§2's surface row is one line, so this fixes the details before building. Read from the code at `a96afac`; decisions are proposals for review, not yet confirmed.

**D-1 — A new `TaskSheet.kibbleDrive` case, not `.event(id)`.** The Drive is not an `EventDefinition` (§6c: its own registry), and the `.event` case resolves through `EventRegistry` and renders nothing for it (`MergeBoardView.swift`, task-sheet switch). The panel is a new view, `KibbleDrivePanelView`, modelled on `EventSheetView`.

**D-2 — The tile.** One `TrayTile`, mounted in the conditionals group beside `parallelBoardTile`:
- Present while `viewModel.kibbleDrive` exists **and** `isMonetizationUnlocked` (§2: reuse D7's gate as-is). Present whether or not purchased, since the unpurchased tile is the offer (§2).
- `icon` and name from the running `KibbleDriveEventDefinition`; warm orange tint (the DEBUG button's colour, to keep one identity).
- `status: .progress(points / 300)`. A 40pt tile cannot show price, lock state or next rung; the panel does. The next rung goes in `accessibilityText`.
- `showsBadge` = `!kibbleDriveClaimableRungs.isEmpty`, so the red dot appears only after purchase, when there is something to collect.
- `urgency` from the same `deadlineRank(remaining:total:)` the other timed tiles use, which also sorts it toward the front as the 3-day window closes. Forfeit-on-close (§7 Q4) is what makes that matter.

**D-3 — The panel.** One scrolling sheet:
1. **Header**: name, `timerLabel`, `points / 300`, a progress bar with the 15 rung thresholds as ticks.
2. **Buy banner**, only while `!purchased` and the product loaded: headline *"Earn up to 540 Kibble"*, the store price. Same mechanics as `passUnlockSection`: set `pendingKibbleDriveEventID = drive.eventID` before `purchase`, so the TOCTOU guard has what it checks.
3. **Rung list**, 15 rows, top to bottom by threshold. Four states:

| State | Look | Tap |
|---|---|---|
| Below threshold | muted, "N more points" | none |
| Reached, **unpurchased** | full colour, **padlock**, reward visible | none; the banner above is the way out |
| Reached, purchased | full colour, **Claim** | `claimKibbleDriveRung(index:)` |
| Claimed | tick, dimmed | none |

   Reached-but-locked rows are the coercive part (§2): points and rewards visible, release behind the purchase. Card-pack rungs 10 and 15 show a pack glyph beside the kibble.
4. **Footer caption**: *"Unclaimed rewards are lost when the Drive ends."* Honest disclosure of §7 Q4.

**D-4 — Claiming is one tap per rung, no "Claim all".** §2 says the serial tapping is the payoff and must not be auto-claimed. Claim feedback should reuse whatever `MilestoneRowView` already does on a claim; I did not verify what that is, so check it when building rather than assuming a kibble-flight animation exists.

**D-5 — Disclose the catch-up grant before the purchase (my addition).** When `kibbleDriveCatchUpGrant()` is above 0, the banner adds *"+N bonus points on purchase"*. §6d built the grant but nothing in the UI says it exists, and a player deciding on day 3 is the one it helps. Cheap, and on D9's side: it removes a reason to hesitate.

**D-6 — The DEBUG button moves, not disappears.** §6d said the UI retires it. But a `simctl`-installed build has no StoreKit configuration, so the real buy button stays hidden (the same gap as Reward Ladder rung 1). Move the simulated purchase inside the panel under `#if DEBUG` and remove the HUD one, so the panel is testable without StoreKit.

**D-7 — Verification constraint.** No Drive is live on the day this was written: the 11 Sep window closed on 14 Sep and the next, `kibble_drive_20261009`, opens on **9 Oct 2026**. The Simulator has no date override (§6c), so on-screen checks either wait for that window or seed `kibbleDrive` through the existing debug path, as §6b/§6d did.

**Tasks** (one per session, game playable after each):
- **6.1** `TaskSheet.kibbleDrive`, the tile, and a placeholder panel (header only).
- **6.2** Buy banner, including the grant line (D-5), and moving the DEBUG purchase (D-6).
- **6.3** Rung rows and claiming.
- **6.4** On-screen acceptance (step 7).

**Resolved 8 Oct 2026:** D-2's tile is **not** gated on `isMonetizationUnlocked` (it shows whenever a Drive is running), and D-5's bonus-points line is wanted. One consequence to settle in 6.2: with the tile visible before D7 unlocks, the panel's **buy banner should still respect `isMonetizationUnlocked`**, or D7's "no monetization in session one" is bypassed through the Drive.

**Task 6.1 IMPLEMENTED (8 Oct 2026):** `TaskSheet.kibbleDrive`, `kibbleDriveTile` in the tray's conditional group, and `KibbleDrivePanelView` with the header only (name, countdown, points, progress bar with rung ticks; a short "ended" message if the window closed under an open sheet). No schema change. Written without a Swift toolchain, so CI is the first build; no on-screen check until a Drive is live (9 Oct) or state is seeded.

**Task 6.2 IMPLEMENTED (8 Oct 2026):** the buy banner in `KibbleDrivePanelView`, shown only while unpurchased: headline *"Earn up to 540 Kibble"*, one line explaining that points accrue either way, the *"+N bonus points on purchase"* line when `kibbleDriveCatchUpGrant()` is above 0, and the store price button. The button sets `pendingKibbleDriveEventID` before purchasing (the TOCTOU guard's input) and renders only when `isMonetizationUnlocked` and the product loaded, so the tile showing early does not bypass D7. The HUD DEBUG button is removed; a `#if DEBUG` "Simulate purchase" button now lives in the banner (D-6). Written without a Swift toolchain, so CI is the first build; no on-screen check until a Drive is live (9 Oct) or state is seeded. Rung rows (6.3) not started.

**Task 6.3 IMPLEMENTED (8 Oct 2026):** the 15 rung rows in `KibbleDrivePanelView`, in the four states of §6f D-3 (below threshold: "N more"; reached and unpurchased: padlock; reached and purchased: Claim!; claimed: tick), plus the *"Unclaimed rewards are lost when the Drive ends"* caption. One tap per rung, no "Claim all". **D-4's check came back empty:** `MilestoneRowView` has no claim animation, only the row flipping to "Claimed", so there is no existing kibble-flight to reuse and none was added; the board-animation burst of `Spec_BoardAnimation_Draft.md` §3 stays unused here. Whether the claim needs more feedback is an on-screen question. Written without a Swift toolchain, so CI is the first build; no on-screen check until a Drive is live (9 Oct) or state is seeded. Task 6.4 (acceptance) remains.

### 6g. Step 5 retention argument (8 Oct 2026) — written for D9; recommends deferring

D9 (retention outranks monetization) says a change that costs revenue must be justified by retention, and one that raises revenue at a retention cost must say so. §3.4's reposition of `energyLarge`/`energyXL` was decided on 4 Sep, before D9, and for a revenue reason: the pack should not lose a kibble-per-dollar comparison to the Drive. This section tests it against D9 using the code at `2254afc`. **Design only, nothing built.**

**What the reposition changes, computed.** `DogTagKibbleExchange` sells 100 kibble per exchange at 15 / 30 / 60 tags, then 60 flat, resetting daily. Exchanges are whole, so leftover tags are stranded. Kibble-equivalent = instant kibble + 100 per affordable exchange:

| Pack | Instant kibble | Kibble-equivalent, fresh ladder | Kibble-equivalent, ladder already used |
|---|---|---|---|
| Large today (120 k, 40 tags) | 120 | 220 | 120 |
| Large proposed (60 k, 70 tags) | **60** | 260 | 160 |
| XL today (250 k, 80 tags) | 250 | 450 | 350 |
| XL proposed (120 k, 150 tags) | **120** | 420 | 320 |

So total value is roughly preserved (Large up, XL slightly down). What changes is **how it arrives**: instant kibble roughly halves on both, and the rest becomes tags the player must spend through the exchange. Spawners go 1→2 and 2→3.

**Against D9:**
- **Against retention.** Phase 3 designed the wall as the moment of relief: hit zero kibble, see the ladder, buy a pack. A pack that now gives half the kibble instantly and asks the player to open the exchange for the rest makes the worst moment of a session feel stingier, which is the retention-negative direction D9 rules out.
- **Against retention, second.** Extra `fosterHome` producers each take a board cell (`placeProducerReward` pays 10 kibble instead when none is free), on a board the economy model treats as congestion-limited. I did not verify how much a Foster Home is worth: `isShopProducer` marks the rescue-tier producers as superseded by family spawners, yet the packs still hand them out.
- **For retention.** Little. More tags help a player who wants board items from the Dog Tag store, and a pack bought at the wall is somewhat richer on a fresh ladder. Neither is the reason the change was proposed.
- **The motive is revenue protection**, not retention: it removes a comparison that may not exist. The Drive is a 3-day, earn-by-playing offer at 108 kibble/$ every ~4 weeks; the pack is instant relief at 24 kibble/$. They are different purchases, and there is no evidence yet that anyone would trade one for the other.

**Options**
- **A. Ship §3.4 as written.** Fails the D9 test above and is a live-SKU revenue experiment with no telemetry to read it.
- **B. Add, don't subtract.** Keep instant kibble (120 / 250) and add the tags and spawner on top. Retention-positive and consistent with D9, but costs revenue per sale and needs `EconomySimulation` to price the extra tag volume (§3.6 already flags tags as a faucet by another route).
- **C. Defer.** Leave the packs alone, ship the Drive, and revisit after the first live window using `PlayerCommerceState` (purchase count, average value, days since last purchase), which has recorded from first launch.

**Recommendation: C.** It is the only option that needs no guess, and the thing it waits for (whether the Drive actually cannibalizes `energyLarge`) is cheap to observe. If the data shows cannibalization, B is the version that fits D9. §3.4's table stays as a recorded proposal, not an instruction.

**Decided 8 Oct 2026 (Tim): C, defer.** The `energyLarge`/`energyXL` packs are left as they are. Step 5 is not built, and §3.4's table stays a recorded proposal. Revisit after the first live Drive window using `PlayerCommerceState`; if the data shows the Drive cannibalizing `energyLarge`, option B is the version to pick up.

**Trigger amended 10 Nov 2026 (owner decision):** three Drive windows ran before launch with no players, so `PlayerCommerceState` holds nothing to read. The revisit now happens after **the first Drive window after launch**. Decision C itself is unchanged.

### 6h. Task 6.4 acceptance checklist (8 Oct 2026) — to be run on a build, results to be recorded here

Steps 1–6.3 are on main and CI-green, but **no part of the Drive UI has been seen running**. This is the manual pass. Nothing below can be done from a cloud session: it needs an Xcode Debug build on a Simulator or device.

**Timing facts that change how you test.**
- Windows are parsed as UTC dates, so `kibble_drive_20261009` runs **2026-10-09 00:00 UTC to 2026-10-12 00:00 UTC**. Check what that is in your timezone.
- **The Drive is created only on a cold launch** inside the window (`checkEventLifecycle` is launch-only, §6c). Backgrounding and reopening the app is not enough: terminate it and launch again.
- Simulators have no date override, so the forfeit step (11) cannot be run on a Simulator until the window really ends.
- Points per action: easy / medium / hard quest claim = 8 / 15 / 30; order claim = 1; sweeping all three daily tasks = 25. Rung 1 is at 10 points.

| # | Do | Expect | Result |
|---|---|---|---|
| 1 | Cold launch after the window opens, **monetization still locked** | An orange box tile in the tray with an empty progress bar. It shows even though monetization is locked (decided 8 Oct). | **PASS.** Cold launch with monetization locked: orange box tile, empty bar, no red dot. The tray starts collapsed to one column, so the tile needed a swipe to find. |
| 2 | Tap the tile | Sheet titled "Kibble Drive": name, countdown such as `2d 11h left`, `0 / 300`, a progress bar with 15 tick marks, 15 rows all reading "N more", and the caption "Unclaimed rewards are lost when the Drive ends." | **PASS.** Sheet title, `2d 21h left`, `0 / 300`, 15-segment bar, 15 rows reading "N more", and the caption. |
| 3 | Look at the buy banner | "Earn up to 540 Kibble" and the explanatory line. **No price button** on a `simctl`/Debug build (no StoreKit configuration, so the product never loads). A Debug-only "Simulate purchase" button is present. | **PASS.** "Earn up to 540 Kibble" and the Debug button present; no price button. |
| 4 | Claim a medium quest from the quest sheet | Drive points rise by 15 and the weekly Care Points bar rises by the same 15 (credited to both, not split). Tile bar moves; panel shows `15 / 300`. | **PASS (partial).** Two Easy claims: Drive points and `carePointsThisWeek` each +8, then +16, read from the save file (not the tile bar). A Medium claim was not tested then; it **passed 30 Dec 2026** on a test Drive (+15 to both, sheet `15 / 300`, tile bar moved; `KibbleDrive_6h_Results.md`). |
| 5 | Reopen the panel with 15 points, unpurchased | Rung 1 (10) is full colour with a **padlock**, not a Claim button. Rung 2 (22) still reads "7 more". | **PASS.** At 20 points unpurchased: padlock on rung 1, rung 2 reads "2 more". |
| 6 | Check for the bonus line | "+N bonus points on purchase" shows only if time has elapsed in the window and you are behind par (105 points per day), at most half your banked points. At window open it should be absent. | **PASS.** Absent at 20 points (ahead of par, about 9.7 at that hour); "+2 bonus points on purchase" shown when seeded at 4 points. |
| 7 | Unlock monetization (Debug lock button), then tap "Simulate purchase" | Banner disappears. Points rise by the bonus shown in step 6 (or not at all if none). Reached rungs show **Claim!**. The tile gets a red dot. | **PASS.** Banner gone, rung 1 shows Claim!. Purchase with 4 points seeded went 4 to 6, matching the +2 shown. The red dot was not captured before the claim; seen at step 10. |
| 8 | Tap Claim on rung 1 | Kibble rises by 30. The row flips to a tick and "Claimed". The Claim button cannot be pressed again. The red dot clears once no rung is claimable. | **PASS.** Kibble 111 to 141, green tick and "Claimed", red dot cleared. A second Claim press was not tried (covered by `KibbleDriveLadderTests`). |
| 9 | Terminate and cold launch again, still inside the window | Points, purchased state and the claimed rung are all unchanged. The Drive was not recreated. | **PASS.** Points, purchased state and claimed rung survived a terminate and cold launch; the Drive was not recreated. |
| 10 | **Seed the top of the ladder.** With the app terminated, edit `kibbleDrive` in `gameState.json` to `points: 300, purchased: true, claimedRungs: []` (the technique §6b and §6d used), then launch | All 15 rows show Claim!. Claim them one by one: kibble rises by 540 in total, rung 10 queues a star4 card pack and rung 15 a star5 pack, and the tile bar is full. | **PASS.** Seeded 300 and purchased: full bar, red dot, 15 Claim! rows. Kibble 141 to 681 (+540); `pendingCardPacks` gained star4 and star5. |
| 11 | After 2026-10-12 00:00 UTC, cold launch | The tile is gone and the sheet, if reached, says "This Kibble Drive has ended." Unclaimed rungs are forfeit. Covered by `KibbleDriveLifecycleTests`; this is the on-device confirmation. | **PASS (11 Nov 2026).** Run on the Simulator with a patched save holding a purchased `kibble_drive_20261106` Drive (ended 2026-11-09) at 150 points with unclaimed rungs. On cold launch the Drive state was dropped from the save, no rungs were paid out, and the tray showed only the nine always-present tiles, with no Drive tile. The "has ended" line cannot be reached this way: with no tile, nothing opens the sheet. Details in `specs/KibbleDrive_6h_Results.md`. |

**Layout checks, any step:** all 15 rows scroll inside the sheet without clipping; the reward pills ("+40 Kibble", "5-Star Pack") stay on one line; nothing overlaps at your largest Dynamic Type setting.

**What this pass cannot verify.**
- **The `isMonetizationUnlocked` gate on the real price button, by eye.** On a build with no StoreKit configuration the product never loads, so the button is hidden whatever the gate says, and a pass in step 3 proves nothing about the gate. **Now covered by `KibbleDriveGateTests` (8 Oct 2026):** the condition moved out of the view into `MergeBoardViewModel.isKibbleDriveBuyAvailable` (running, unpurchased, `isMonetizationUnlocked`) so it can be tested; six tests cover wall-only, level-only, both, already purchased, no Drive, and that it tracks the shared D7 condition. Seeing the button itself still needs an Xcode Run with a StoreKit configuration file.
- **The real StoreKit purchase**, `pendingKibbleDriveEventID` surviving the purchase sheet, and redelivery through `listenForTransactions()`. Same outstanding gap as the Reward Ladder.
- **A purchase sheet straddling the window boundary.** Needs a controllable clock as well as StoreKit.

Write results into the table, and record anything unexpected under the step it appeared in.

**Seeding without hand-editing JSON:** `scripts/seed_kibble_drive.sh POINTS true|false` (added 9 Oct 2026) finds the booted Simulator's save, backs up the original once, and sets points, purchase and an empty claimed list; `--restore` puts the original back. Stop the app before running it. It defaults to the Debug Simulator bundle ID `com.timothyherburger.pawsanctuary1`.

**Run of 9 Oct 2026** (iPhone 17 Pro simulator, iOS 26.5, Debug build of `main`, window open with 2d 21h left). Steps 1–10 passed. Three findings, all fixed in the follow-up PR:
- **Reward pills wrapped at the default text size.** On rungs 10 and 15, "+40 Kibble" wrapped to two lines beside the star-pack pill, and with a Claim button showing "4-Star Pack"/"5-Star Pack" wrapped too. Fixed by stacking a rung's pills vertically and giving the action control a fixed size.
- **The largest Dynamic Type size broke the sheet.** The header wrapped ("Kibble / Drive", "300 / / 300"), "10 points" split, "+30 Kibble" clipped to "+3", "Claimed" clipped to "Claime / d" and "Claim!" was clipped. Fixed with a separate stacked layout at accessibility sizes for both the header and the rows. **A large blank gap above the header at the top of the sheet was also seen and is not addressed**: its cause is unknown (no code in the panel adds top space), so recheck it after this fix.

**Recheck after the fixes, 9 Oct 2026 (Mac session, main at `74b455b`, iPhone 17 Pro iOS 26.5, Debug).**
- **Default size: pass.** Rows 1–15 render with no wrapping. The kibble and pack pills stack vertically on rungs 10 and 15 and nothing clips. Scrolling is clean.
- **Pack note: pass.** Claiming rung 10 flipped the row to the tick and "Claimed" and showed "Pack added to your cards".
- **Largest size (accessibility-extra-extra-extra-large): pass.** Header stacks as icon / "Kibble Drive" / "2d 10h left" / "300 / 300" with none of the earlier splits. Rows stack the threshold, the reward and a full-width "Claim!" with no clipping.
- **Blank gap above the header: not a bug.** It appeared only in a screenshot taken mid-bounce after a scroll-to-top swipe. A screenshot taken a moment later showed the header directly under the nav bar. It was rubber-band overscroll; the earlier sighting was most likely the same. Nothing to fix.
- **Not done in this run:** a Medium-quest claim (passed 30 Dec 2026), the haptic (not observable in the Simulator), and step 11 (needs the clock past 2026-10-12 00:00 UTC).
- **`scripts/seed_kibble_drive.sh` ran for the first time on a real Simulator:** `300 true` seeded correctly (claimedRungs cleared, original kept) and `--restore` put the original back. Its simctl container lookup works.
- **A claim needed more feedback than the row flipping to "Claimed"**, and nothing said a pack had been queued on rungs 10 and 15. Added a success haptic on each claim and a "Pack added to your cards" note on claimed pack rungs.

Other notes from the run: the Debug simulator build installed as `com.timothyherburger.pawsanctuary1`, not `…pawsanctuary` as the instructions said (the `…1` suffix is not limited to device builds); `claimedRungs` is 0-indexed in the save; the screenshot lags a tap by about a second. The simulator was a fresh install with no prior save. **Still to verify:** the layout fixes at both default and largest text sizes, a Medium-quest claim, and step 11 after the window closes.

## 7. Open questions

1. ~~**§3.4's price collision with `energyLarge`**~~ — **resolved 4 Sep 2026: reposition the pack.** Contents proposal in §3.4; the live-SKU revenue risk is accepted, not eliminated.
2. ~~**§3.5's kibble-per-point ratio**~~ — **resolved 4 Sep 2026: computed, 7.1 spent vs 1.80 paid, ~3.9× margin.** Both blockers are clear; §3.3's numbers can be treated as final pending playtest.
3. ~~**Does an unpurchased player accrue points?**~~ — **resolved 12 Sep 2026: yes, accrue always.** Confirmed by Tim rather than assumed, as this entry asked. Implemented and tested in §6b; the alternative was rejected both for being a materially weaker offer and for making a late purchaser structurally unable to finish, which is question 5 made worse.
4. ~~**Forfeit on close**~~ — **resolved 12 Sep 2026: forfeit, as §2 proposed.** Confirmed by Tim, so the divergence from the Reward Ladder's no-expiry posture is deliberate rather than accidental — the Ladder sells rungs, the Drive sells a window in which to earn them. Implemented in §6c, where it also turns out to carry structural weight: state never surviving the gap between two Drives is what makes the `eventID` comparison sufficient to prevent stale-point leaks.
5. ~~**Refund exposure.**~~ — **resolved 12 Sep 2026: a late-purchase catch-up grant**, chosen by Tim over the hard stop. Implemented in §6d, which also records that this question was **smaller than it looks once question 3 was answered** — under accrue-always a late buyer keeps everything they earned, so a late purchase costs remaining earning time rather than progress. The grant is capped by the buyer's own banked points, not topped up to par, because a flat top-up would hand an inactive day-3 buyer the whole ladder. **The underlying gap remains: there is still no StoreKit revocation flow**, same as the Reward Ladder.
6. **What the reference's own completion banner meant** — `Capture_Log.md` 4 Sep finding 4 records the reference showing "Challenges complete!" over visibly unfilled bars. If that is a second, separate task set feeding the ladder, this spec's single-accumulator model is missing a layer. Unresolved from the capture; queued for deep dive.

---

## 8. Out of scope

- Any change to `carePointsPerOrder` / `carePointsPerDailySweep` / quest point values. The broadcast reads the existing faucet; it does not retune it.
- Re-pointing the weekly Bronze/Silver/Gold bar. §4a decided against that once, deliberately.
- `Phase2_Economy_Model.xlsx`. §3.6 is a proposal.
- The reference's ranking/leaderboard surface (`Capture_Log.md` 4 Sep finding 5) — a different feature that happened to be in the same capture.
- Any animation work beyond reusing `Spec_BoardAnimation_Draft.md` §3's existing burst.
