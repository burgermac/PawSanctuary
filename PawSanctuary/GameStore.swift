//
//  GameStore.swift
//  PawSanctuary
//
//  Single Codable snapshot of the whole game + one save/load path.
//  Replaces the dozen scattered UserDefaults keys that previously held
//  fragments of progress (and left board/inventory/currency unsaved).
//

import Foundation
import os

// ============================================================
// MARK: - GAME STATE SNAPSHOT
// ============================================================

/// A complete, serialisable snapshot of a play session. Everything needed to
/// restore the game exactly as the player left it lives here.
struct GameState: Codable {
    /// Schema version — lets us migrate or discard incompatible saves later.
    var version: Int = 1

    // Board (cells carry their own animals + producers)
    var board: [[BoardCell]]

    // Currencies & counters
    var kibble: Int
    var dogTags: Int
    var score: Int
    var rescueCount: Int    // animals spawned from producers
    var ambassadors: Int    // animal chains completed (reached top tier)
    var mergeCount: Int
    var secondsUntilNextKibble: Int

    // Progression
    var playerLevel: Int
    var playerXP: Int
    var unlockedChainIDs: [ChainID]

    // Inventory
    var inventory: [BoardItem?]
    var inventoryRow1Unlocked: Bool
    var inventoryRow2Unlocked: Bool

    // Quests / challenges / orders
    var activeQuests: [Quest]
    var dailyChallenges: [DailyChallenge]
    var dailyChallengeStreak: Int
    var dailyChallengeBonusClaimed: Bool
    var adoptionOrders: [AdoptionOrder]
    // Urgent order (v29, Phase 5 Task 5.2) — separate from the persistent slots
    // above. `nil` while `urgentOrderCooldownRemaining` counts down after a miss.
    var urgentOrder: AdoptionOrder? = nil
    var urgentOrderTimeRemaining: Double = 0
    var urgentOrderCooldownRemaining: Double = 0

    // Spotlight
    var spotlightMergesThisWeek: Int

    // Material accumulator & producer storage (Phase 3)
    /// Per-tier counts for each material chain. Keys are ChainIDs; values are [Int] of length 6.
    /// Replaces the old slot-based toolInventory (v20 → v21 migration).
    var materialCounts: [ChainID: [Int]]
    /// Designated storage: one slot per ProducerLevel, keyed by rawValue.
    /// Slots are shown as grayed-out until playerLevel >= level.storageUnlockLevel.
    /// Never holds `.familySpawner` tiles — see `familySpawnerStorage` below.
    var producerStorage: [Int: ProducerTile]
    /// Overflow: producers retired before their designated slot unlocked land here temporarily.
    /// Never holds `.familySpawner` tiles — see `familySpawnerStorage` below.
    var overflowProducerStorage: [ProducerTile?]
    /// Per-species storage for family spawners (v32). Keyed by `AnimalSpecies.rawValue`.
    /// Every family spawner shares the single `ProducerLevel.familySpawner` rawValue, so
    /// they can't use `producerStorage`'s per-level keying — that would let only one
    /// family spawner exist in storage at a time, system-wide, with every other one
    /// silently falling into `overflowProducerStorage` where the Producers tab (which
    /// only ever showed shop producers) couldn't display it. This is a dedicated slot
    /// per unlocked family instead.
    var familySpawnerStorage: [String: ProducerTile] = [:]

    // Sanctuary map (Phase 4) — stable area IDs for completed builds.
    var completedAreaIDs: [String]
    /// Upgrade tier reached per area, keyed by stable area ID.
    /// 0 (or absent) = built only; 1 = first upgrade; 2 = fully upgraded.
    var areaUpgradeLevels: [String: Int]

    // Spawn multiplier (1 / 2 / 4 / 8) — which tier board spawners produce per tap
    var spawnMultiplier: Int

    // Card pack collection system
    var cardInventory: [String: Int]    // cardID → copies owned (≥1 = collected)
    var starCount: Int                  // stars earned from duplicate cards
    var completedAlbumIDs: [String]     // albums the player has claimed the reward for
    var pendingCardPacks: [CardPackType] // packs waiting to be opened
    var jokerCards: Int                 // common wild cards (fill any missing common)
    var rareJokerCards: Int             // rare wild cards (fill any missing rare)

    // Card trading (Game Center + CloudKit)
    var pendingOutgoingTrades: [CardTrade]   // trades this player has sent
    var pendingIncomingTrades: [CardTrade]   // received trades not yet claimed
    var cardsSentToday: Int
    var lastCardSendDate: Date?

    // Coins & weekly/monthly goal system (Phase 5)
    var coins: Int
    var coinsEarnedThisWeek: Int
    var weeklyGoalBronzeClaimed: Bool
    var weeklyGoalSilverClaimed: Bool
    var weeklyGoalGoldClaimed: Bool
    var lastWeeklyGoalReset: Date?
    var weeklyGoldCompletions: Int   // gold weeks hit this calendar month
    var monthlyGoalClaimed: Bool
    var lastMonthlyGoalReset: Date?

    // Care Points (v38) — the task-completion pool. Shares the weekly goal's
    // reset boundary (`checkWeeklyGoalReset`) rather than carrying its own.
    var carePointsThisWeek: Int = 0
    /// Raw values of `CarePointTier` already claimed this week.
    var claimedCarePointTiers: [Int] = []

    /// Smile points banked toward the current bundle (v39). Cycles rather than
    /// resetting weekly — see `claimSmileBundle`.
    var smilePointsBanked: Int = 0

    // Date-based bookkeeping (consolidated from the old scattered keys)
    var lastLoginDate: Date?
    var loginStreak: Int
    var loginDayIndex: Int
    /// Lifetime days the game was opened (v43), for the Total Days track.
    var loginTotalDays: Int = 0
    /// The player's board look (v44, specs/Spec_BoardThemes.md), and whether the
    /// one-time first-choice sheet has been offered.
    var boardTheme: BoardTheme = .meadow
    var boardThemePrompted: Bool = false
    /// Trophy page slots filled per family (v45, specs/Spec_GoldenBallTrophyPage.md).
    /// Key is AnimalSpecies.rawValue.
    var trophyCounts: [String: Int] = [:]
    /// Collection-level prizes already paid (v46, specs/Spec_AlbumGrandPrize.md).
    /// Holds collection IDs, e.g. "collection.1". Never cleared.
    var claimedCollectionPrizeIDs: [String] = []
    /// Tutorial moments already shown or done, as `TutorialMoment` raw values
    /// (v47, specs/Spec_ContextTutorial.md §6). Kept as strings so a moment a
    /// later build adds survives a load and save in this one.
    var seenTutorialMoments: [String] = []
    var lastDailyChallengeReset: Date?
    var lastSpotlightWeek: Int

    // Rewarded ads (v12)
    var adsWatchedToday: Int
    var lastAdWatchDate: Date?

    // Board expansion (v13) — kept for Codable backwards-compat; no longer written by new saves.
    var purchasedBoardRows: Int = 0

    // Sanctuary Pass (v14)
    var passLastClaimDate: Date?

    // Loyalty Club (v15)
    var loyaltyClubDayIndex: Int
    var loyaltyClubLastClaimDate: Date?
    var loyaltyClubStreak: Int

    // Events (v16)
    var eventProgress: EventProgress

    // Invite-a-friend (v17)
    var inviteProgress: InviteProgress

    // Ambassador collection quest (v18) — progress toward "collect 3 fully merged animals → 500 coins"
    var ambassadorQuestProgress: Int = 0

    // Material dispensing queue (v20) — one lot per pending toolbox; player taps tile to collect one item at a time
    var pendingMaterialLots: [[BoardItem]] = []

    // Pity tracking (v22/v23) — per-family spawner pity state (spawnsSinceLastRare/Epic).
    // Keys are ChainIDs; values are PityState structs. Reset to [:] on migration from v22.
    var pityStates: [String: PityState] = [:]

    // Superpower system (v24) — per-family unlock + active-ability runtime state.
    var unlockedSuperpowerSpecies: [String] = []       // AnimalSpecies.rawValue of unlocked families
    var superpowerCooldownEnds: [String: Double] = [:] // species.rawValue → Unix timestamp (when cooldown expires)
    var lagomorphMergeCount: Int = 0                   // Lagomorphs Multiply: every 4th merge spawns 2 Stage-1s
    var lastMergeTimestamp: Double = 0                 // Unix timestamp of last successful merge (Ursids Hibernate)
    var lastMergedSpeciesRaw: String? = nil            // Primates Mimic: family of the last successful merge
    var equineSprintRemaining: Double = 0              // seconds of Sprint (Equines) currently active
    var pouchItems: [BoardItem?] = [nil, nil]          // Marsupials Pouch: 2 off-board storage slots
    var pouchExpiryTimestamp: Double = 0               // Unix timestamp when Pouch expires (0 = inactive)

    // Player commerce state (v26) — offer targeting / difficulty scaling / Phase 3 first-purchase gate.
    var commerce: PlayerCommerceState = PlayerCommerceState()

    // Local play instrumentation (v41) — closes the "no playtest data" gap
    // `Spec_DailyHandInTasks.md` §5c records. Record-only, never transmitted.
    var playtestMetrics: PlaytestMetrics = PlaytestMetrics()

    // Economy correction (v27, Phase 2)
    /// Deepest animal tier ever reached by merging. Scales every recirculation channel.
    var deepestUnlockedTier: Int = 0
    /// Dog Tag → Kibble exchanges made since `lastExchangeResetDate`; drives the escalating ladder.
    var dogTagExchangesToday: Int = 0
    var lastExchangeResetDate: Date? = nil
    /// Daily-rotating Dog Tag store stock (3 slots, one purchase each).
    var dogTagStoreSlots: [DogTagStoreSlot] = []
    var lastDogTagStoreRotation: Date? = nil
    /// The 6 power-up slots. Persisted as of v27 — before that the array was
    /// rebuilt empty on every launch, silently discarding earned power-ups.
    /// Task 2.2 requires the rolled effect to survive save/load, which is only
    /// meaningful if its container does too.
    var powerUpInventory: [BoardItem?] = Array(repeating: nil, count: 6)

    /// Wall-clock time the snapshot was taken, used to advance timers for the
    /// span the app was closed. Optional so pre-existing saves still decode.
    var lastActiveDate: Date?

    // Live-ops primitives (v30, Phase 6a) — nothing writes to these yet; see
    // LiveOpsEngine.swift's TokenWallet / ProgressTrack.
    /// Named-currency balances, keyed by token ID.
    var eventTokenWallets: [String: Int] = [:]
    /// Per-track claimed-milestone state, keyed by track ID.
    var progressTracks: [String: TrackState] = [:]

    /// Event IDs whose Event Pass paid lane has been purchased (v31, Phase 6b
    /// Pass). Per-event, not global — buying the Pass for one event doesn't
    /// carry over to the next one the way the Sanctuary Pass subscription
    /// does. Deliberately not named anything containing "sanctuary" or
    /// reusing IAPProduct.sanctuaryPass — see specs/Spec_Phase6b_Pass.md §0.
    var passUnlockedEventIDs: Set<String> = []

    /// Trade IDs already granted locally via `claimIncomingTrade` (v33, bug fix).
    /// Guards against re-granting the same card if `CardTradeBackend.markClaimed`
    /// never confirms on CloudKit — the record stays `pending` and would otherwise
    /// be re-fetched into `pendingIncomingTrades` and claimed a second time.
    ///
    /// Ordered oldest-first and capped at `maxClaimedTradeIDs` (TODO.md PERF-05,
    /// found 8 Aug 2026) — insert-only for the life of a save would otherwise grow
    /// this unbounded for an active trader. It only needs to remember a trade
    /// until CloudKit confirmation lands, not forever, so evicting the oldest
    /// entries once the cap is hit is safe. `[UUID]` rather than `Set<UUID>`
    /// because eviction needs insertion order; encodes to the same JSON array
    /// shape either way, so no migration was needed for the type change.
    var claimedTradeIDs: [UUID] = []

    /// Piggy bank fill (v34, Gap_Analysis_Round2 3.4). Skimmed from every
    /// `earnCoins` call, capped at `piggyBankCap`, cracked for Dog Tags.
    var piggyBankCoins: Int = 0

    /// Free chest cooldown (v35, Gap_Analysis_Round2 3.6). `.distantPast` means
    /// ready now — a fresh save gets its first chest immediately. Derived live
    /// like `ProducerTile.readyAt`, never ticked by hand.
    var freeChestReadyAt: Date = .distantPast

    /// Parallel Board event's in-progress board + energy (v36, Phase 6b,
    /// Task 3.7, design authority: force-quit mid-event must not lose
    /// progress). `nil` when no parallel-board event is active. Optional, so
    /// no `additiveDefaultsSinceV8` entry is needed — restoring it is a
    /// one-shot seed for a freshly (re)created `ParallelBoardCoordinator` at
    /// launch (`MergeBoardViewModel.checkEventLifecycle()`), not state kept
    /// in sync afterward; `captureState()` reads the live coordinator
    /// directly on every subsequent save.
    var parallelBoardState: ParallelBoardSaveState? = nil

    /// The running Kibble Drive's points/claims/purchase state (v42,
    /// `specs/Spec_KibbleDrive_Draft.md` §5). `nil` when no Drive is scheduled,
    /// which is the normal state — the Drive runs on a ~4-week cadence, not
    /// continuously. Optional, so no `additiveDefaultsSinceV8` entry is needed;
    /// see `parallelBoardState` above for the same reasoning.
    ///
    /// Event-scoped by `KibbleDriveState.eventID` rather than global: a
    /// finished Drive's points must not carry into the next one. Nothing reads
    /// or writes this yet — §6 step 2 adds the first writer.
    var kibbleDrive: KibbleDriveState? = nil

    /// Event definitions pinned when first seen active, keyed by event id
    /// (v50, `Spec_RemoteEventData.md` §5.5). In the save so that pins follow
    /// iCloud sync (Q3). Non-Optional, so it has an `additiveDefaultsSinceV8`
    /// entry. Nothing reads or writes this yet — task 7.2.4 adds both, and
    /// must also carry it through `captureState()`.
    var eventPins: [String: EventPin] = [:]
}

// ============================================================
// MARK: - EVENT PIN
// ============================================================

/// A started event's dates and track, frozen as first seen so that a later
/// event file cannot change them (`Spec_RemoteEventData.md` §5.5).
struct EventPin: Codable, Equatable, Sendable {
    var id: String
    var kind: RemoteEventKind
    var start: Date
    var end: Date
    /// `nil` for a Kibble Drive, whose ladder stays code (V7).
    var track: [TrackMilestone]?
}

// ============================================================
// MARK: - GAME STORE
// ============================================================

/// The one place that reads/writes the persisted game.
///
/// Storage layers (in order of authority on load):
///   • **Local file** — `Application Support/PawSanctuary/gameState.json`, written
///     atomically. The primary store; the per-second autosave writes here.
///   • **Backup slot** — `gameState.backup.json`. A last-known-good copy refreshed
///     on each successful launch; used to recover if the main file is unreadable.
///   • **iCloud** — `NSUbiquitousKeyValueStore`, for cross-device sync. Degrades
///     gracefully: with no iCloud entitlement/account these calls are harmless
///     no-ops and the game simply runs on local storage.
///
/// On load, local and iCloud copies are reconciled by `lastActiveDate`
/// (most-recently-active device wins).
enum GameStore {

    /// The schema version this build understands. Bump it whenever a change to
    /// `GameState` makes old saves unreadable — and add migration handling below.
    /// v2: generalized chain model (BoardItem(chainID,tier) replaced MergeItem(species,stage)).
    /// v3: ProducerTile gains chargesRemaining (finite spawner charges, Phase 1).
    /// v4: GameState gains supplyCount; supply chains + producers added (Phase 2).
    /// v5: toolInventory + producerStorage added; tool & material chains added (Phase 3).
    /// v6: three material chains (wood/metal/cement) + toolbox consumable; producerStorage
    ///     changed to [Int:ProducerTile] with one designated slot per ProducerLevel;
    ///     overflowProducerStorage added for producers retired before their slot unlocks.
    /// v7: completedAreaIDs added for Phase 4 sanctuary map construction.
    /// v8: coins, weekly/monthly goal state, areaUpgradeLevels, and AdoptionOrder.rewardCoins (Phase 5).
    /// v9: spawnMultiplier added; animal producers now use kibble-based spawn (no charges/cooldown).
    /// v10: card pack system — cardInventory, starCount, completedAlbumIDs, pendingCardPacks, jokers.
    ///      AdoptionOrder.rewardCardPack added; LevelUpReward.cardPack added.
    /// v11: card trading — pendingOutgoingTrades, pendingIncomingTrades, cardsSentToday, lastCardSendDate.
    /// v12: rewarded ads — adsWatchedToday, lastAdWatchDate.
    /// v13: board expansion — purchasedBoardRows.
    /// v14: sanctuary pass — passLastClaimDate.
    /// v15: loyalty club — loyaltyClubDayIndex, loyaltyClubLastClaimDate, loyaltyClubStreak.
    /// v16: events — eventProgress.
    /// v17: invite-a-friend — inviteProgress.
    /// v18: animal chains reduced 10→9 tiers (stray removed). Shift all animal
    ///      board/inventory item tiers, adoption order wantedTiers, and quest
    ///      reachTier(.animal) goals down by 1 (clamped at 0).
    /// v19: ambassador collection quest — ambassadorQuestProgress.
    /// v20: material dispensing queue — pendingMaterialLots (toolbox tap-to-collect).
    /// v21: limitless material accumulator — toolInventory replaced by materialCounts dict.
    /// v22: pity tracking — pityStates dict added (additive; empty default for old saves).
    /// v23: pityStates type changed [String:Int]→[String:PityState]; sub-object chains registered.
    /// v25: AdoptionOrder's rewardDogTags/rewardCoins/rewardCardPack collapse into
    ///      rewards: [OrderReward] (Phase 1, Task 1.1); OrderRewardRegistry rider hook (Task 1.2).
    /// v26: commerce: PlayerCommerceState added (Phase 1, Task 1.4) — purchase history
    ///      and kibble-wall events, for Phase 3 offer targeting/gating. Additive.
    /// v27: economy correction (Phase 2). BoardItem gains an optional `rarity` carrying
    ///      the effect rolled onto a completed sub-object; GameState gains
    ///      deepestUnlockedTier, the Dog Tag ladder's daily counters, and the Dog Tag
    ///      store's stock. Existing top-tier sub-objects are assigned Speed Burst
    ///      rather than re-rolled, so nobody is retroactively handed a rare effect.
    /// v28: animal chains shrink 15 tiers → 12 (Phase 2b). Every stored animal tier
    ///      is remapped: 0–8 unchanged, 9–11 collapse to 8, 12–14 shift to 9–11.
    ///      Applied at the shared migration exit rather than only in the v27 step,
    ///      because the dispatch table is flat — see `finishMigration(_:from:)`.
    /// v29: order roles split (Phase 5, Task 5.2). `AdoptionOrder.timeRemaining` is
    ///      gone — the persistent slots no longer expire. A single separate urgent
    ///      order (urgentOrder / urgentOrderTimeRemaining / urgentOrderCooldownRemaining)
    ///      now carries the short fuse. Structural: the old per-order key is
    ///      removed, not just superseded.
    /// v30: live-ops primitives (Phase 6a). GameState gains eventTokenWallets
    ///      (token ID -> balance) and progressTracks (track ID -> TrackState).
    ///      Purely additive; nothing writes to either yet.
    /// v31: Event Pass paid-lane unlock (Phase 6b, Pass). GameState gains
    ///      passUnlockedEventIDs (Set of event IDs whose paid lane was
    ///      purchased). Purely additive.
    /// v32: family spawners get dedicated per-species storage (bug fix, not a
    ///      phase task). `familySpawnerStorage: [String: ProducerTile]` added.
    ///      All `.familySpawner` tiles previously stranded in `producerStorage`
    ///      (only one, system-wide, could ever occupy that shared-key slot) or
    ///      `overflowProducerStorage` (invisible — the Producers tab only ever
    ///      rendered shop producers) are swept into their correct per-species
    ///      slot so existing saves recover spawners the old scheme lost track of.
    /// v33: claimedTradeIDs added (bug fix, not a phase task). Makes
    ///      claimIncomingTrade idempotent against a still-`pending` CloudKit
    ///      record being re-fetched after markClaimed fails to confirm — without
    ///      it the same incoming trade could be claimed, and its card granted,
    ///      more than once. Purely additive.
    /// v34: piggyBankCoins added (Gap_Analysis_Round2 3.4). Purely additive.
    /// v35: freeChestReadyAt added (Gap_Analysis_Round2 3.6). Purely additive.
    /// v36: parallelBoardState added (Phase 6b, Task 3.7). Optional — purely
    ///      additive, no default needed.
    /// v37: adoption orders become baskets. The flat
    ///      `wantedChainID`/`wantedTier`/`wantedCount`/`fulfilled` quartet on
    ///      every `AdoptionOrder` collapses into `lines: [OrderLine]`.
    ///      **Structural, not additive** — the old keys are removed rather than
    ///      left to linger (same call as v28→v29's `timeRemaining` and v24→v25).
    ///      The rewrite runs in `finishMigration` for every source version, not
    ///      in one step function, because the dispatch table is flat.
    /// v38: Care Points added (specs/Spec_OrdersAndTasks_Draft.md §4) —
    ///      `carePointsThisWeek` / `claimedCarePointTiers`. Purely additive;
    ///      both are non-Optional, so they need `additiveDefaultsSinceV8`
    ///      entries or older saves fail to decode.
    /// v39: smilePointsBanked added (specs/Spec_OrdersAndTasks_Draft.md §2).
    ///      Purely additive; non-Optional, so it needs an
    ///      `additiveDefaultsSinceV8` entry.
    /// v40: daily challenges become hand-in baskets (`Spec_DailyHandInTasks.md`).
    ///      `DailyChallenge` loses `goal`/`progress` and gains
    ///      `lines: [DailyTaskLine]` + `coinReward` + `isClaimed`. **Structural,
    ///      not additive** — the day's challenges are regenerated in
    ///      `finishMigration` for every sourceVersion < 40, since the old
    ///      counted-event shape has no meaningful basket equivalent.
    /// v41: playtestMetrics added (`#if DEBUG` instrumentation). Purely
    ///      additive; non-Optional, so it needs an `additiveDefaultsSinceV8`
    ///      entry.
    /// v42: kibbleDrive added (`specs/Spec_KibbleDrive_Draft.md` §5, step 1 of
    ///      §6). Optional — purely additive, no default needed, same as v36's
    ///      parallelBoardState. Nothing writes to it yet.
    ///
    /// (The v40 and v41 entries above were reconstructed 12 Sep 2026 from the
    /// dispatch table and `Spec_DailyHandInTasks.md`; they were never recorded
    /// when those versions shipped, which left this history jumping v39 → v42.)
    /// v43: loginTotalDays added (`specs/Spec_TotalDaysTrack.md`). Non-Optional,
    ///      so it has an `additiveDefaultsSinceV8` entry; a migrating save starts
    ///      the track at zero.
    /// v44: boardTheme + boardThemePrompted added (`specs/Spec_BoardThemes.md`).
    ///      Both non-Optional, so both have `additiveDefaultsSinceV8` entries; a
    ///      migrating save starts on Meadow and has not yet been offered the
    ///      first-choice sheet.
    /// v45: trophyCounts added (`specs/Spec_GoldenBallTrophyPage.md`). Non-Optional,
    ///      so it has an `additiveDefaultsSinceV8` entry; a migrating save starts
    ///      with every family's page empty.
    /// v46: claimedCollectionPrizeIDs added (`specs/Spec_AlbumGrandPrize.md`).
    /// v47: seenTutorialMoments added; older saves get the moments they have
    /// evidently done marked seen (`specs/Spec_ContextTutorial.md` §6.3).
    ///      Non-Optional, so it has an `additiveDefaultsSinceV8` entry; a
    ///      migrating save starts with no collection prize claimed (owner Q4 a:
    ///      a save that already finished every set may still claim once).
    /// v48: `ProducerLevel.kibbleCrate` (raw value 30) added (`specs/Spec_CardsAndChests.md`
    ///      §4.2). No new field and nothing non-Optional: no older save holds a crate, so
    ///      the step only stamps the version, and an older build cannot decode level 30.
    /// v49: `ProducerTile.pieceTier` and `.capacity` added (cards and chests stage 5), so a
    ///      Kibble Crate can carry its own piece tier and charge count. Both Optional, so no
    ///      default is needed and an unsized tile decodes with the level's defaults; the step
    ///      only stamps the version (an older build would silently drop the sizes).
    /// v50: eventPins added (`specs/Spec_RemoteEventData.md` §7.3). Non-Optional, so it has
    ///      an `additiveDefaultsSinceV8` entry; a migrating save starts with no pins.
    ///      Nothing writes it yet.
    static let currentVersion = 50

    /// Minimal "envelope" used to read just the version before committing to a
    /// full decode. This is the seam where future v1→v2 migrations will branch.
    private struct SaveEnvelope: Codable { var version: Int }

    private static let cloudKey = "pawSanctuary.gameState"

    /// Set when the most recent `load()` had to discard a save from schema v1–v7 —
    /// versions that predate every migration path below and can't be recovered.
    /// `nil` after a `load()` that found a usable state (local, backup, or cloud) even
    /// if an old-format copy was encountered along the way. Callers check this right
    /// after a `nil` result from `load()` to tell the difference between "no save ever
    /// existed" and "a save existed but couldn't be restored" (QA-08) — surfacing that
    /// distinction to the player is the caller's responsibility.
    /// nonisolated(unsafe): GameStore's static methods are only ever called from the
    /// MainActor-isolated ViewModel, matching the pattern used elsewhere in this codebase
    /// (see MergeBoardViewModel.regenTimer) for state that's single-threaded in practice.
    private(set) nonisolated(unsafe) static var discardedIncompatibleVersion: Int? = nil

    // MARK: Storage locations

    /// Redirects the save files somewhere else entirely. Nil in the app.
    ///
    /// The seam exists for tests that want a directory of their own; the
    /// blanket protection below means no suite has to remember to use it.
    ///
    /// nonisolated(unsafe): same reasoning as `discardedIncompatibleVersion`
    /// above — set once from the test's own thread before any save runs.
    nonisolated(unsafe) static var folderOverride: URL? = nil

    /// True when XCTest is loaded into the process.
    ///
    /// The test bundle's host is the app itself, so tests run inside the app's
    /// own container and reach for the same Application Support path the real
    /// game uses. `PersistenceTests` clears that path in both `setUp` and
    /// `tearDown` — its own tearDown comment calls it "the shared store" — so
    /// running the suite wiped whatever game was on the Simulator.
    ///
    /// That is not just a lost save. It manufactures states that look exactly
    /// like production bugs: a board that comes back empty with currencies it
    /// never earned reads as a broken migration, and costs real time to rule
    /// out. This project verifies features by playing them on screen, so a
    /// test run and a manual check could not coexist.
    static var isRunningUnderTests: Bool {
        NSClassFromString("XCTestCase") != nil
    }

    /// `Application Support/PawSanctuary/` (created on demand), or a sandbox
    /// beside it under test.
    private static var folderURL: URL {
        if let folderOverride { return folderOverride }
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory,
                                                 in: .userDomainMask,
                                                 appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let root = base.appendingPathComponent("PawSanctuary", isDirectory: true)
        // Structural rather than behavioural: a new suite cannot reintroduce
        // the problem by forgetting to opt in, and tests keep the real
        // filenames so the migration cases that plant raw files still work.
        return isRunningUnderTests
            ? root.appendingPathComponent("TestSandbox", isDirectory: true)
            : root
    }
    /// Internal (not private) so unit tests can plant/inspect files.
    static var mainFileURL:   URL { folderURL.appendingPathComponent("gameState.json") }
    static var backupFileURL: URL { folderURL.appendingPathComponent("gameState.backup.json") }
    /// The downloaded event file's cache, beside the save and not in `Caches/`,
    /// which iOS may purge (Spec_RemoteEventData.md §5.4). Not part of the
    /// save: `clear()` leaves it alone.
    static var eventCatalogCacheURL: URL { folderURL.appendingPathComponent("eventCatalog.json") }

    /// True only when the iCloud KVS entitlement is provisioned *and* the user
    /// is signed into iCloud. Accessing NSUbiquitousKeyValueStore.default without
    /// the entitlement logs "BUG IN CLIENT OF KVS" on-device, so we guard every
    /// call site behind this check and never touch .default when it returns false.
    ///
    /// `ubiquityIdentityToken` alone only proves the *user* is signed in, not that
    /// this app holds the entitlement, so the provisioning flag is checked first
    /// (`iCloudKVSProvisioned`, `AnimalSpecies.swift`).
    private static var isCloudAvailable: Bool {
        iCloudKVSProvisioned && FileManager.default.ubiquityIdentityToken != nil
    }

    /// Guards write ordering: `save()`/`saveAndSync()` each capture state
    /// synchronously but write it off the calling thread, so two overlapping
    /// calls need active protection against finishing out of order (TODO.md,
    /// "Back-to-back persist() calls can race each other's disk write",
    /// found 18 Aug 2026 writing the Reward Ladder's persistence tests).
    ///
    /// Two earlier designs here were each individually insufficient:
    ///
    /// 1. A wall-clock `Date()` timestamp, rejecting any write whose
    ///    timestamp wasn't strictly greater than the last accepted one.
    ///    Broke because three purchases fired back-to-back with no gap can
    ///    call `Date()` fast enough to get the *identical* value (clock
    ///    resolution coarser than the call spacing), and the strict `>`
    ///    comparison then silently rejected the second write as "not newer"
    ///    even though it legitimately was.
    ///
    /// 2. Swapping the timestamp for a monotonic `Int` sequence (never
    ///    ties) but keeping `Task.detached` for the actual write. This
    ///    fixed the tie but missed the deeper issue: three back-to-back
    ///    calls generate three *ascending* sequence numbers, and every
    ///    ascending write passes the "newer than the last accepted" check —
    ///    the guard only ever rejects a write that arrives *after* a
    ///    numerically higher one was already accepted. It does nothing to
    ///    stop three independently-scheduled `Task.detached` closures that
    ///    *all* passed the guard from racing each other to `writeLocal`
    ///    concurrently, so whichever one's disk write physically finishes
    ///    last wins — not necessarily the one with the highest sequence.
    ///    Reproduced as a deterministic (not flaky) failure: three
    ///    back-to-back purchases lost the third one's write on every run,
    ///    even with a multi-second wait for the writes to land.
    ///
    /// The real fix needs two parts together: `writeQueue` below is a
    /// *serial* queue, so writes physically execute one at a time in the
    /// order they were enqueued — no two writes are ever in flight at once,
    /// so "which one finishes last" isn't a race anymore. `shouldWrite`
    /// stays as defense-in-depth for the case this serial ordering doesn't
    /// cover on its own: an explicitly inverted call order (an
    /// older-sequence write issued after a newer one, e.g. a stale write
    /// queued before a newer one already landed — see the "regardless of
    /// call order" tests in PersistenceTests.swift).
    private static let writeQueue = DispatchQueue(label: "com.pawsanctuary.gamestore.write", qos: .utility)

    /// Returns `true` (and records `sequence` as the new high-water mark)
    /// only if this write is newer than the most recently accepted one.
    /// Must only be called from a block already running on `writeQueue`.
    private static func shouldWrite(sequence: Int) -> Bool {
        lastWrittenSequence.withLock { last in
            guard sequence > last else { return false }
            last = sequence
            return true
        }
    }
    private static let lastWrittenSequence = OSAllocatedUnfairLock(initialState: 0)

    // MARK: Public API

    /// Fast local save — used by the per-second autosave. Writes the main file only.
    /// State is captured on the caller's actor; encoding and disk I/O run on
    /// `writeQueue`, off the main thread but strictly serialized against
    /// every other save/saveAndSync/saveNow call (see `writeQueue`'s doc
    /// comment for why serialization, not just the sequence guard, is required).
    static func save(_ state: GameState, sequence: Int) {
        writeQueue.async {
            guard shouldWrite(sequence: sequence) else { return }
            guard let data = encode(state) else { return }
            writeLocal(data)
        }
    }

    /// Local save **plus** an iCloud push. Call at meaningful moments (e.g. when the
    /// app backgrounds) so another device gets the latest state, without paying for
    /// cloud writes every single second.
    static func saveAndSync(_ state: GameState, sequence: Int) {
        writeQueue.async {
            guard shouldWrite(sequence: sequence) else { return }
            guard let data = encode(state) else { return }
            writeLocal(data)
            writeCloud(data)
        }
    }

    /// Synchronous save for moments that cannot tolerate deferral — principally
    /// app backgrounding, where a deferred write may never run before iOS
    /// suspends the process. Uses `writeQueue.sync` rather than writing
    /// directly on the caller's thread: this still blocks the caller until
    /// the write is durably on disk (satisfying the "can't wait" requirement),
    /// while queuing behind — and staying correctly ordered against — any
    /// save()/saveAndSync() calls already in flight on the same queue.
    /// Routine periodic saves should keep using `save()` / `saveAndSync()`,
    /// which return immediately (PERF-01).
    static func saveNow(_ state: GameState, sequence: Int) {
        writeQueue.sync {
            guard shouldWrite(sequence: sequence) else { return }
            guard let data = encode(state) else { return }
            writeLocal(data)
            writeBackup(data)
            if isCloudAvailable { writeCloud(data) }
        }
    }

    /// Loads the best available state: reconciles the local file and the iCloud copy
    /// (most-recently-active wins) and recovers from the backup slot if the main file
    /// is missing or unreadable. Returns `nil` only when no usable save exists.
    static func load() -> GameState? {
        discardedIncompatibleVersion = nil
        let localState = readValid(try? Data(contentsOf: mainFileURL)) ?? recoverFromBackup()
        let cloudState = isCloudAvailable
            ? readValid(NSUbiquitousKeyValueStore.default.data(forKey: cloudKey))
            : nil

        guard let chosen = mostRecent(localState, cloudState) else { return nil }

        // A usable state was found (local, backup, or cloud) — any old-format copy
        // encountered along the way was superseded, not lost.
        discardedIncompatibleVersion = nil

        // Make every slot consistent with the winning state, and refresh the
        // last-known-good backup from a state we just validated. Local writes
        // stay synchronous — they're cheap, and callers (see
        // testRecoversFromBackupWhenMainFileIsCorrupt) depend on the backup
        // promotion having already happened by the time load() returns. The
        // iCloud push is the one with unbounded latency (network round trip +
        // NSUbiquitousKeyValueStore), so it alone is moved off the main thread
        // (PERF-01) rather than blocking cold launch on it.
        if let data = encode(chosen) {
            writeLocal(data)
            writeBackup(data)
            Task.detached(priority: .utility) { writeCloud(data) }
        }
        return chosen
    }

    /// The `eventPins` of the save `load()` would choose, for the launch
    /// catalog, which has to be built before the view model that loads the
    /// save (`EventCatalogLoader`). Read-only: it writes, restores and syncs
    /// nothing, so `load()` still does its own recovery afterwards.
    static func peekEventPins() -> [String: EventPin] {
        let localState = readValid(try? Data(contentsOf: mainFileURL))
            ?? readValid(try? Data(contentsOf: backupFileURL))
        let cloudState = isCloudAvailable
            ? readValid(NSUbiquitousKeyValueStore.default.data(forKey: cloudKey))
            : nil
        return mostRecent(localState, cloudState)?.eventPins ?? [:]
    }

    /// Wipes every persisted copy (local file, backup, iCloud).
    ///
    /// The whole wipe runs *inside* `writeQueue` (synchronously). `save()` /
    /// `saveAndSync()` enqueue their writes there and return before the write
    /// lands, so a wipe that ran on the caller's thread could be overtaken by
    /// an already-queued write that then recreates the file and bumps
    /// `lastWrittenSequence` right after this reset it. Queuing the wipe
    /// behind those writes closes that window: once `clear()` returns, no
    /// write issued before the call is still pending. That is what lets the
    /// persistence tests use `clear()` in `setUp`/`tearDown` as a real
    /// isolation barrier — a stray async write from the previous test can no
    /// longer land on the shared file (or poison the sequence high-water
    /// mark) mid-way through the next one.
    static func clear() {
        writeQueue.sync {
            try? FileManager.default.removeItem(at: mainFileURL)
            try? FileManager.default.removeItem(at: backupFileURL)
            if isCloudAvailable {
                NSUbiquitousKeyValueStore.default.removeObject(forKey: cloudKey)
                NSUbiquitousKeyValueStore.default.synchronize()
            }
            // Required for correctness, not just symmetry: each fresh
            // MergeBoardViewModel instance's own sequence counter restarts at 0
            // (see lastWrittenSequence's doc comment), so without this reset a
            // new test's first legitimate write would be rejected as stale
            // against whatever high-water mark the previous test left behind.
            lastWrittenSequence.withLock { $0 = 0 }
        }
    }

    /// Blocks until every `save()` / `saveAndSync()` write enqueued before
    /// this call has finished landing on disk. Those two return as soon as the
    /// write is *queued*, not when it completes, so a test that reads back
    /// what it just saved has to let the serial `writeQueue` drain first.
    /// Replaces the fixed `DispatchQueue.asyncAfter` delays the persistence
    /// tests used to approximate this with — those guessed at a safe delay and
    /// broke intermittently under CI scheduling load. (`saveNow()` already
    /// blocks; this is only needed after the async variants.)
    static func flushPendingWrites() {
        writeQueue.sync { }
    }

    // MARK: Encoding & version checking

    /// Encodes a snapshot, always stamped with the current schema version.
    private static func encode(_ state: GameState) -> Data? {
        var stamped = state
        stamped.version = currentVersion
        do { return try JSONEncoder().encode(stamped) }
        catch { assertionFailure("GameStore: encode failed — \(error)"); return nil }
    }

    /// Decodes + version-checks a blob. Returns `nil` for missing / wrong-version /
    /// corrupt data — the single gate every storage layer passes through on load.
    private static func readValid(_ data: Data?) -> GameState? {
        guard let data else { return nil }
        // Read the version first so we discard intentionally, not by accident.
        let version = (try? JSONDecoder().decode(SaveEnvelope.self, from: data))?.version ?? 0
        if version == 8 { return migrateByInjecting(from: 8, defaults: ["spawnMultiplier": 1,
                                                                 "cardInventory": [:],
                                                                 "starCount": 0,
                                                                 "completedAlbumIDs": [],
                                                                 "pendingCardPacks": [],
                                                                 "jokerCards": 0,
                                                                 "rareJokerCards": 0], into: data) }
        if version == 9 { return migrateByInjecting(from: 9, defaults: ["cardInventory": [:],
                                                                "starCount": 0,
                                                                "completedAlbumIDs": [],
                                                                "pendingCardPacks": [],
                                                                "jokerCards": 0,
                                                                "rareJokerCards": 0,
                                                                "pendingOutgoingTrades": [],
                                                                "pendingIncomingTrades": [],
                                                                "cardsSentToday": 0], into: data) }
        if version == 10 { return migrateByInjecting(from: 10, defaults: ["pendingOutgoingTrades": [],
                                                                 "pendingIncomingTrades": [],
                                                                 "cardsSentToday": 0], into: data) }
        if version == 11 { return migrateByInjecting(from: 11, defaults: ["adsWatchedToday": 0], into: data) }
        if version == 12 { return migrateByInjecting(from: 12, defaults: ["purchasedBoardRows": 0], into: data) }
        if version == 13 { return migrateByInjecting(from: 13, defaults: [:], into: data) }   // passLastClaimDate optional — no default needed
        if version == 14 { return migrateByInjecting(from: 14, defaults: ["loyaltyClubDayIndex": 0,
                                                                  "loyaltyClubStreak": 0], into: data) }
        if version == 15 { return migrateByInjecting(from: 15, defaults: ["eventProgress": ["eventId": "", "coinsEarned": 0, "claimedMilestones": []]], into: data) }
        if version == 16 { return migrateByInjecting(from: 16, defaults: ["inviteProgress": ["invitesSent": 0, "claimedMilestones": []]], into: data) }
        if version == 17 { return migrateV17toV18(data) }
        if version == 18 { return migrateByInjecting(from: 18, defaults: ["ambassadorQuestProgress": 0], into: data) }
        if version == 19 { return migrateByInjecting(from: 19, defaults: ["pendingMaterialLots": []], into: data) }
        if version == 20 { return migrateV20toV21(data) }
        if version == 21 { return migrateV21toV22(data) }
        if version == 22 { return migrateV22toV23(data) }
        if version == 23 { return migrateV23toV24(data) }
        if version == 24 { return migrateV24toV25(data) }
        if version == 25 { return migrateV25toV26(data) }
        if version == 26 { return migrateV26toV27(data) }
        if version == 27 { return migrateV27toV28(data) }
        if version == 28 { return migrateV28toV29(data) }
        if version == 29 { return migrateByInjecting(from: 29, defaults: [:], into: data) }   // eventTokenWallets/progressTracks covered by additiveDefaultsSinceV8
        if version == 30 { return migrateByInjecting(from: 30, defaults: [:], into: data) }   // passUnlockedEventIDs covered by additiveDefaultsSinceV8
        if version == 31 { return migrateByInjecting(from: 31, defaults: [:], into: data) }   // familySpawnerStorage: sweep runs in finishMigration for every sourceVersion < 32
        if version == 32 { return migrateByInjecting(from: 32, defaults: [:], into: data) }   // claimedTradeIDs covered by additiveDefaultsSinceV8
        if version == 33 { return migrateByInjecting(from: 33, defaults: [:], into: data) }   // piggyBankCoins covered by additiveDefaultsSinceV8
        if version == 34 { return migrateByInjecting(from: 34, defaults: [:], into: data) }   // freeChestReadyAt covered by additiveDefaultsSinceV8
        if version == 35 { return migrateByInjecting(from: 35, defaults: [:], into: data) }   // parallelBoardState is Optional — no default needed
        if version == 36 { return migrateByInjecting(from: 36, defaults: [:], into: data) }   // order baskets: rewrite runs in finishMigration for every sourceVersion < 37
        if version == 37 { return migrateByInjecting(from: 37, defaults: [:], into: data) }   // carePointsThisWeek/claimedCarePointTiers covered by additiveDefaultsSinceV8
        if version == 38 { return migrateByInjecting(from: 38, defaults: [:], into: data) }   // smilePointsBanked covered by additiveDefaultsSinceV8
        if version == 39 { return migrateByInjecting(from: 39, defaults: [:], into: data) }   // daily hand-in tasks: reset runs in finishMigration for every sourceVersion < 40
        if version == 40 { return migrateByInjecting(from: 40, defaults: [:], into: data) }   // playtestMetrics covered by additiveDefaultsSinceV8
        if version == 41 { return migrateByInjecting(from: 41, defaults: [:], into: data) }   // kibbleDrive is Optional — no default needed
        if version == 42 { return migrateByInjecting(from: 42, defaults: [:], into: data) }   // loginTotalDays covered by additiveDefaultsSinceV8
        if version == 44 { return migrateByInjecting(from: 44, defaults: [:], into: data) }   // trophyCounts covered by additiveDefaultsSinceV8
        if version == 43 { return migrateByInjecting(from: 43, defaults: [:], into: data) }   // boardTheme / boardThemePrompted covered by additiveDefaultsSinceV8
        if version == 45 { return migrateByInjecting(from: 45, defaults: [:], into: data) }   // claimedCollectionPrizeIDs covered by additiveDefaultsSinceV8
        if version == 46 { return migrateByInjecting(from: 46, defaults: [:], into: data) }   // seenTutorialMoments: inference runs in finishMigration for every sourceVersion < 47
        if version == 47 { return migrateByInjecting(from: 47, defaults: [:], into: data) }   // kibbleCrate is a new ProducerLevel case; no existing save holds it
        if version == 48 { return migrateByInjecting(from: 48, defaults: [:], into: data) }   // ProducerTile.pieceTier/capacity are Optional — no default needed
        if version == 49 { return migrateByInjecting(from: 49, defaults: [:], into: data) }   // eventPins covered by additiveDefaultsSinceV8
        if version >= 1 && version < 8 {
            // Pre-Phase-0 saves — predate the generalized chain model entirely, so there's
            // no sensible migration path. Record why, rather than discarding silently (QA-08).
            print("[GameStore] discarding save from schema v\(version) — predates all migration paths (earliest supported migration starts at v8)")
            discardedIncompatibleVersion = version
            return nil
        }
        guard version == currentVersion else { return nil }
        do { return try JSONDecoder().decode(GameState.self, from: data) }
        catch { assertionFailure("GameStore: decode v\(version) failed — \(error)"); return nil }
    }

    /// Injects missing keys with default values, stamps the current version, and re-decodes.
    /// Used for additive schema migrations (new nullable/defaultable fields only).
    private static func migrateByInjecting(from sourceVersion: Int,
                                           defaults: [String: Any],
                                           into data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for (key, value) in defaults where json[key] == nil { json[key] = value }
        return finishMigration(&json, from: sourceVersion)
    }

    /// Every field added since v8 that is **not** Optional, with the value a save
    /// predating it should get.
    ///
    /// This exists because the migration table is flat, not chained: a v19 save
    /// dispatches to exactly one function that jumps straight to `currentVersion`,
    /// so it never passes through the v20…v26 steps that would have added their
    /// fields. Swift's synthesized `Decodable` does **not** fall back to a
    /// property's default value for a missing key — it throws `keyNotFound` — so
    /// any non-Optional field not listed here makes older saves undecodable and
    /// silently discarded. (That is why `commerce` had to be added: a genuine v24
    /// save could not load without it.)
    ///
    /// Optional stored properties need no entry — `decodeIfPresent` already
    /// yields nil for them.
    private static var additiveDefaultsSinceV8: [String: Any] { [
        // v10 — card packs
        "cardInventory": [String: Int](), "starCount": 0, "completedAlbumIDs": [String](),
        "pendingCardPacks": [String](), "jokerCards": 0, "rareJokerCards": 0,
        // v11 — card trading
        "pendingOutgoingTrades": [Any](), "pendingIncomingTrades": [Any](), "cardsSentToday": 0,
        // v12–v13
        "adsWatchedToday": 0, "purchasedBoardRows": 0,
        // v15 — loyalty club
        "loyaltyClubDayIndex": 0, "loyaltyClubStreak": 0,
        // v16–v17
        "eventProgress": ["eventId": "", "coinsEarned": 0, "claimedMilestones": [String]()],
        "inviteProgress": ["invitesSent": 0, "claimedMilestones": [String]()],
        // v19–v22
        "ambassadorQuestProgress": 0, "pendingMaterialLots": [Any](),
        "materialCounts": [String: [Int]](), "pityStates": [String: Any](),
        // v24 — superpowers
        "unlockedSuperpowerSpecies": [String](), "superpowerCooldownEnds": [String: Double](),
        "lagomorphMergeCount": 0, "lastMergeTimestamp": 0.0, "equineSprintRemaining": 0.0,
        "pouchItems": [NSNull(), NSNull()], "pouchExpiryTimestamp": 0.0,
        // v26 — commerce
        "commerce": ["purchaseCount": 0, "totalSpendMicros": 0,
                     "wallEventsTotal": 0, "hasReachedFirstWall": false],
        // v41 — local play instrumentation. Non-Optional, so it needs an entry
        // here or every pre-v41 save fails to decode; only the non-Optional
        // fields are listed, exactly as `commerce` above does.
        "playtestMetrics": ["activeDayCount": 0,
                            "questClaimsEasy": 0, "questClaimsMedium": 0,
                            "questClaimsHard": 0, "questClaimsLegendary": 0,
                            "toolboxesPlaced": 0, "materialUnitsAbsorbed": 0,
                            "dailyTaskClaims": 0, "dailyTaskDaysFullySwept": 0,
                            "boardSampleCount": 0, "spawnersOnBoardTotal": 0,
                            "spawnersStashedTotal": 0, "occupiedCellsTotal": 0,
                            "unlockedCellsTotal": 0],
        // v27 — economy correction
        "deepestUnlockedTier": 0, "dogTagExchangesToday": 0,
        "dogTagStoreSlots": [Any](),
        "powerUpInventory": [NSNull(), NSNull(), NSNull(), NSNull(), NSNull(), NSNull()],
        // v29 — urgent order timer/cooldown (Phase 5, Task 5.2). `urgentOrder`
        // itself is Optional and needs no entry here.
        "urgentOrderTimeRemaining": 0.0, "urgentOrderCooldownRemaining": 0.0,
        // v30 — live-ops primitives (Phase 6a): token wallet + progress track state.
        "eventTokenWallets": [String: Int](), "progressTracks": [String: Any](),
        // v31 — Event Pass paid-lane unlock (Phase 6b, Pass).
        "passUnlockedEventIDs": [String](),
        // v32 — family spawner storage (bug fix). Base default; `finishMigration`
        // overwrites this with any stray family spawners it recovers.
        "familySpawnerStorage": [String: Any](),
        // v33 — claimed-incoming-trade guard (bug fix).
        "claimedTradeIDs": [String](),
        // v34 — piggy bank (Gap_Analysis_Round2 3.4).
        "piggyBankCoins": 0,
        // v35 — free chest (Gap_Analysis_Round2 3.6). 0 = 2001-01-01 in
        // Codable's default Date encoding (timeIntervalSinceReferenceDate) —
        // safely in the past, so a migrated save's first chest is ready now.
        "freeChestReadyAt": 0,
        // v38 — Care Points. A migrating save starts the week at zero with
        // nothing claimed, so its first Care Point bar begins cleanly.
        "carePointsThisWeek": 0, "claimedCarePointTiers": [Int](),
        // v39 — Smile points. A migrating save starts its first bundle empty.
        "smilePointsBanked": 0,
        // v43 — Total Days login track. A migrating save starts it at zero.
        "loginTotalDays": 0,
        // v44 — Board themes. A migrating save starts on Meadow, un-prompted.
        "boardTheme": "meadow", "boardThemePrompted": false,
        // v45 — Trophy pages. A migrating save starts with every page empty.
        "trophyCounts": [String: Int](),
        // v46 — Album grand prize. A migrating save starts with no collection
        // prize claimed, even if every set is already complete (owner Q4 a).
        "claimedCollectionPrizeIDs": [String](),
        // v47 — Context tutorial. Empty here; `finishMigration` then fills it
        // from what the save shows the player has already done.
        "seenTutorialMoments": [String](),
        // v50 — Started-event pins. A migrating save starts with none.
        "eventPins": [String: Any](),
    ] }

    /// Fills in every post-v8 default the blob is missing, applies any tier-space
    /// remap the source version predates, stamps the version, decodes.
    /// The single exit point shared by all migration paths.
    ///
    /// `sourceVersion` matters because the dispatch table is flat: a v19 save jumps
    /// straight here without passing through v20…v27. The 15→12 tier remap therefore
    /// cannot live only in `migrateV27toV28` — every path from a pre-v28 save has to
    /// apply it, exactly once, or those saves arrive at v28 still holding 15-tier
    /// indices and silently point at the wrong animals.
    private static func finishMigration(_ json: inout [String: Any],
                                        from sourceVersion: Int) -> GameState? {
        for (key, value) in additiveDefaultsSinceV8 where json[key] == nil { json[key] = value }
        if sourceVersion < 28 { remapAnimalTiersForTwelveTierChains(&json) }
        if sourceVersion < 32 { recoverStrandedFamilySpawners(&json) }
        // Must run AFTER the v28 tier remap: that rewrites `wantedTier` in place
        // on the old flat shape, so collapsing to `lines` first would hide the
        // key it looks for and strand pre-v28 saves on 15-tier indices.
        if sourceVersion < 37 { collapseOrdersIntoBaskets(&json) }
        if sourceVersion < 40 { resetDailyChallengesForHandIn(&json) }
        if sourceVersion < 47 { inferSeenTutorialMoments(&json) }
        json["version"] = currentVersion
        guard let patched = try? JSONSerialization.data(withJSONObject: json) else { return nil }
        do { return try JSONDecoder().decode(GameState.self, from: patched) }
        catch { assertionFailure("GameStore: migration decode failed — \(error)"); return nil }
    }

    // MARK: v47 — tutorial moments inferred from the save

    /// Marks each tutorial moment seen when the save shows the player has already
    /// done what it teaches (`Spec_ContextTutorial.md` §6.3, owner Q4 a), so an
    /// existing player is not re-taught merging. Evidence is read from the raw
    /// JSON, as the other migration steps do. Moments the save cannot show
    /// (M10, M12, M19) stay unseen. M20's flag is in `UserDefaults` and is read
    /// by the view model, not here (`GameStore` stays free of `UserDefaults`).
    private static func inferSeenTutorialMoments(_ json: inout [String: Any]) {
        func int(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? 0 }
        let metrics = json["playtestMetrics"] as? [String: Any]
        let commerce = json["commerce"] as? [String: Any]
        let merged = int(json["mergeCount"]) > 0
        let level2 = int(json["playerLevel"]) >= 2
        let deliveredAnOrder = (json["adoptionOrders"] as? [[String: Any]])?
            .contains { ($0["isClaimed"] as? Bool) == true } ?? false
        let hasBasketItem = (json["inventory"] as? [Any])?.contains { !($0 is NSNull) } ?? false
        let builtAnArea = !((json["completedAreaIDs"] as? [Any])?.isEmpty ?? true)
        let ownsACard = !((json["cardInventory"] as? [String: Any])?.isEmpty ?? true)
        // Dates encode as seconds since 2001-01-01; the migration default is 0,
        // so anything later means a chest was claimed (a fresh game is distantPast).
        let claimedAChest = ((json["freeChestReadyAt"] as? NSNumber)?.doubleValue ?? 0) > 0

        var seen: [TutorialMoment] = []
        func mark(_ condition: Bool, _ moments: TutorialMoment...) { if condition { seen += moments } }
        mark(merged, .firstSpawn, .firstMerge, .firstQuestClaim)
        mark(level2 || deliveredAnOrder, .orderOnHold, .firstDeliver, .afterDeliver, .splitWarning)
        mark(hasBasketItem, .boardFull, .firstItemStored)
        mark(commerce?["hasReachedFirstWall"] as? Bool == true, .outOfKibble)
        mark(level2, .chainViewer)
        mark(int(metrics?["dailyTaskClaims"]) > 0, .firstDailyHandIn)
        mark(int(metrics?["toolboxesPlaced"]) > 0 || builtAnArea, .toolbox)
        mark(builtAnArea, .mapAreaAffordable)
        mark(ownsACard, .firstCardPack)
        mark(claimedAChest, .freeChest)

        // Stored in the list's own order, without repeats.
        let wanted = Set(seen)
        let existing = json["seenTutorialMoments"] as? [String] ?? []
        let added = TutorialMoment.allCases.filter { wanted.contains($0) && !existing.contains($0.rawValue) }
        json["seenTutorialMoments"] = existing + added.map(\.rawValue)
    }

    // MARK: v40 — daily challenges become hand-in tasks

    /// Empties the persisted `dailyChallenges` array for every save predating
    /// v40 (`Spec_DailyHandInTasks.md` §7).
    ///
    /// The shape changed incompatibly: a pre-v40 entry is
    /// `{goal: QuestGoal, difficulty, progress}` — a counted-event target — and
    /// a v40 entry is `{lines: [DailyTaskLine], difficulty, coinReward,
    /// isClaimed}`, a basket of specific creatures to hand in. There is no
    /// faithful rewrite: "Complete 6 merges" has no basket that means the same
    /// thing, and fabricating one would either hand the player a free payout or
    /// an unreachable ask. Emptying is safe because
    /// `QuestCoordinator.checkDailyChallengeReset` regenerates whenever the
    /// array is empty, so a migrated save gets a fresh set the moment it loads.
    ///
    /// `dailyChallengeBonusClaimed` is deliberately left alone: a player who
    /// already swept today must not be able to sweep again after upgrading.
    /// It clears on its own at the next midnight reset.
    ///
    /// Runs for every save predating v40 regardless of dispatch path — the
    /// migration table is flat, so a v19 save reaches `finishMigration` without
    /// passing through a v39→v40 step. Same reasoning as
    /// `collapseOrdersIntoBaskets`.
    private static func resetDailyChallengesForHandIn(_ json: inout [String: Any]) {
        json["dailyChallenges"] = [Any]()
    }

    // MARK: v37 — adoption orders become baskets

    /// Rewrites every persisted `AdoptionOrder` from the pre-v37 flat shape
    /// (`wantedChainID` / `wantedTier` / `wantedCount` / `fulfilled`) into the
    /// basket shape (`lines: [OrderLine]`), producing exactly one line per
    /// order so a migrated save plays identically to how it was left.
    ///
    /// Runs for every save predating v37 regardless of dispatch path — the
    /// migration table is flat, so a v19 save arrives at `finishMigration`
    /// without passing through a v36→v37 step. Same reasoning as
    /// `recoverStrandedFamilySpawners`.
    ///
    /// Covers both the four persistent orders and the separate `urgentOrder`,
    /// which reuses the same struct. The old keys are removed rather than left
    /// in place: `AdoptionOrder` no longer declares them, so leaving them would
    /// be dead JSON growing every save forever (the v28→v29 `timeRemaining`
    /// precedent).
    private static func collapseOrdersIntoBaskets(_ json: inout [String: Any]) {
        func collapse(_ order: [String: Any]) -> [String: Any] {
            var order = order
            // Already migrated (or authored new) — leave untouched.
            guard order["lines"] == nil else { return order }
            let chainID = order.removeValue(forKey: "wantedChainID") as? String
            let tier = order.removeValue(forKey: "wantedTier") as? Int
            let count = order.removeValue(forKey: "wantedCount") as? Int
            let fulfilled = order.removeValue(forKey: "fulfilled") as? Int
            // A save missing the quartet entirely is corrupt in a way this
            // migration can't invent a fix for. Give it an empty basket rather
            // than a fabricated order: `isComplete` is false for an empty
            // basket, so it sits unclaimable instead of paying out for free.
            guard let chainID, let tier, let count else {
                order["lines"] = [Any]()
                return order
            }
            order["lines"] = [[
                "chainID": chainID,
                "tier": tier,
                "count": count,
                "fulfilled": fulfilled ?? 0,
            ]]
            return order
        }

        if let orders = json["adoptionOrders"] as? [[String: Any]] {
            json["adoptionOrders"] = orders.map(collapse)
        }
        if let urgent = json["urgentOrder"] as? [String: Any] {
            json["urgentOrder"] = collapse(urgent)
        }
    }

    // MARK: v32 — family spawners get dedicated per-species storage

    /// Sweeps `producerStorage` and `overflowProducerStorage` for any
    /// `.familySpawner` tile (rawValue 20, shared by every family) and moves it
    /// into `familySpawnerStorage`, keyed by species. Runs for every save
    /// predating v32, regardless of which dispatch path got it here — the
    /// migration table is flat, so a v19 save reaches `finishMigration`
    /// directly without passing through a hypothetical v31→v32 step.
    private static func recoverStrandedFamilySpawners(_ json: inout [String: Any]) {
        var recovered: [String: Any] = (json["familySpawnerStorage"] as? [String: Any]) ?? [:]

        func isFamilySpawner(_ tile: [String: Any]) -> String? {
            guard let level = tile["level"] as? Int, level == ProducerLevel.familySpawner.rawValue,
                  let species = tile["species"] as? String else { return nil }
            return species
        }

        if var producerStorage = json["producerStorage"] as? [String: Any] {
            for (key, value) in producerStorage {
                guard let tile = value as? [String: Any], let species = isFamilySpawner(tile) else { continue }
                if recovered[species] == nil { recovered[species] = tile }
                producerStorage.removeValue(forKey: key)
            }
            json["producerStorage"] = producerStorage
        }

        if var overflow = json["overflowProducerStorage"] as? [Any] {
            for i in overflow.indices {
                guard let tile = overflow[i] as? [String: Any], let species = isFamilySpawner(tile) else { continue }
                if recovered[species] == nil { recovered[species] = tile }
                overflow[i] = NSNull()
            }
            json["overflowProducerStorage"] = overflow
        }

        json["familySpawnerStorage"] = recovered
    }

    // MARK: v27 → v28 — 15-tier animal chains become 12-tier

    /// v27 → v28: purely a tier-space remap, and the remap itself runs for every
    /// pre-v28 source version inside `finishMigration`. Nothing else to do here.
    private static func migrateV27toV28(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return finishMigration(&json, from: 27)
    }

    /// v28 → v29: order roles split (Phase 5, Task 5.2). Every persistent order's
    /// `timeRemaining` key is dropped — it's no longer a field on `AdoptionOrder`
    /// (structural, so removed rather than left to linger as unused JSON, matching
    /// the v24→v25 precedent). The new urgent-order fields are purely additive and
    /// come from `additiveDefaultsSinceV8` via `finishMigration`: old saves start
    /// with `urgentOrder == nil` and `urgentOrderCooldownRemaining == 0`, which
    /// `AdoptionBoard.ensureUrgentOrder` reads as "spawn one now."
    private static func migrateV28toV29(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if var orders = json["adoptionOrders"] as? [[String: Any]] {
            for i in orders.indices { orders[i].removeValue(forKey: "timeRemaining") }
            json["adoptionOrders"] = orders
        }
        return finishMigration(&json, from: 28)
    }

    /// Maps a stored animal tier from the old 15-tier space into the new 12-tier one.
    ///
    ///     old 0–8   → 0–8   (Eras 1–3, unchanged)
    ///     old 9–11  → 8     (the dropped Era 4 collapses onto the last surviving tier)
    ///     old 12–14 → 9–11  (Era 5 shifts down by three)
    ///
    /// Collapsing 9–11 downward is a demotion, chosen because mapping them upward
    /// would collide with the shifted 12–14 range. Pre-launch this only affects
    /// development saves.
    static func remappedAnimalTier(_ old: Int) -> Int {
        if old <= 8  { return max(0, old) }
        if old <= 11 { return 8 }
        return min(11, old - 3)
    }

    /// Rewrites every animal tier stored anywhere in a save. Sub-object, material
    /// and tool chains have their own tier spaces and are deliberately untouched.
    private static func remapAnimalTiersForTwelveTierChains(_ json: inout [String: Any]) {

        /// A BoardItem dict, remapped in place if it belongs to an animal chain.
        func remapItem(_ item: inout [String: Any]) {
            guard let chainID = item["chainID"] as? String,
                  chainID.hasPrefix("animal."),
                  let tier = item["tier"] as? Int else { return }
            item["tier"] = remappedAnimalTier(tier)
        }

        /// A flat `[BoardItem?]`-shaped array (inventory, power-up slots, pouch).
        func remapItemArray(_ key: String) {
            guard var array = json[key] as? [Any] else { return }
            for i in array.indices {
                guard var item = array[i] as? [String: Any] else { continue }
                remapItem(&item)
                array[i] = item
            }
            json[key] = array
        }

        // ── Board ────────────────────────────────────────────────
        if var board = json["board"] as? [[[String: Any]]] {
            for r in board.indices {
                for c in board[r].indices {
                    guard var item = board[r][c]["item"] as? [String: Any] else { continue }
                    remapItem(&item)
                    board[r][c]["item"] = item
                }
            }
            json["board"] = board
        }

        // ── Item-bearing arrays ──────────────────────────────────
        remapItemArray("inventory")
        remapItemArray("powerUpInventory")   // v27
        remapItemArray("pouchItems")         // v24 — Marsupials Pouch can hold animals

        // ── Pending material lots ([[BoardItem]]) ────────────────
        // Materials have their own tier space, but the lots are typed as BoardItem
        // and remapItem is chain-gated, so this is safe and future-proof.
        if var lots = json["pendingMaterialLots"] as? [[[String: Any]]] {
            for l in lots.indices {
                for i in lots[l].indices { remapItem(&lots[l][i]) }
            }
            json["pendingMaterialLots"] = lots
        }

        // ── Adoption orders: what's wanted, and what's paid out ──
        if var orders = json["adoptionOrders"] as? [[String: Any]] {
            for i in orders.indices {
                if let chainID = orders[i]["wantedChainID"] as? String,
                   chainID.hasPrefix("animal."),
                   let tier = orders[i]["wantedTier"] as? Int {
                    orders[i]["wantedTier"] = remappedAnimalTier(tier)
                }
                // Phase 2 board-item rewards carry payloadID/payloadTier.
                if var rewards = orders[i]["rewards"] as? [[String: Any]] {
                    for r in rewards.indices {
                        guard let payloadID = rewards[r]["payloadID"] as? String,
                              payloadID.hasPrefix("animal."),
                              let tier = rewards[r]["payloadTier"] as? Int else { continue }
                        rewards[r]["payloadTier"] = remappedAnimalTier(tier)
                    }
                    orders[i]["rewards"] = rewards
                }
            }
            json["adoptionOrders"] = orders
        }

        // ── Quest / daily-challenge goals ────────────────────────
        // QuestGoal.reachTier encodes as {"reachTier": {"_0": "animal", "tier": N, "count": C}}
        func remapGoals(_ key: String) {
            guard var quests = json[key] as? [Any] else { return }
            for i in quests.indices {
                guard var quest = quests[i] as? [String: Any],
                      var goal  = quest["goal"] as? [String: Any],
                      var reach = goal["reachTier"] as? [String: Any],
                      (reach["_0"] as? String) == "animal",
                      let tier  = reach["tier"] as? Int else { continue }
                reach["tier"] = remappedAnimalTier(tier)
                goal["reachTier"] = reach
                quest["goal"] = goal
                quests[i] = quest
            }
            json[key] = quests
        }
        remapGoals("activeQuests")
        remapGoals("dailyChallenges")

        // ── Dog Tag store stock (v27) ────────────────────────────
        if var slots = json["dogTagStoreSlots"] as? [[String: Any]] {
            for i in slots.indices {
                guard let chainID = slots[i]["chainID"] as? String,
                      chainID.hasPrefix("animal."),
                      let tier = slots[i]["tier"] as? Int else { continue }
                slots[i]["tier"] = remappedAnimalTier(tier)
            }
            json["dogTagStoreSlots"] = slots
        }

        // ── Scalars carrying an animal tier ──────────────────────
        if let deepest = json["deepestUnlockedTier"] as? Int {
            json["deepestUnlockedTier"] = remappedAnimalTier(deepest)
        }
        // commerce.lastWallTier records which tier the player was blocked on (v26).
        if var commerce = json["commerce"] as? [String: Any],
           let tier = commerce["lastWallTier"] as? Int {
            commerce["lastWallTier"] = remappedAnimalTier(tier)
            json["commerce"] = commerce
        }
    }

    // MARK: Fifteen tiers (Spec_FifteenTiers.md §5) — written and tested, NOT wired

    /// Maps a stored animal tier from the 12-tier space into the 15-tier one
    /// (owner Q2 a, 22 Nov 2026: keep the item the player sees).
    ///
    ///     saved 0–8  → 0–8    (unchanged)
    ///     saved 9–11 → 12–14  (today's top era shifts up by three, keeping its
    ///                           names and art; the restored 9–11 start empty)
    ///
    /// Out-of-range values clamp into 0…14 rather than inventing a tier.
    ///
    /// **Not called yet.** Fifteen-tier task 3 wires this into `finishMigration`
    /// together with the schema bump, the new content and the art (held for the
    /// art and for owner Q3). Until then no save is changed by it.
    static func expandedAnimalTier(_ old: Int) -> Int {
        old <= 8 ? max(0, old) : min(14, old + 3)
    }

    /// Rewrites every animal tier stored in a save from the 12-tier to the
    /// 15-tier space, per the table in Spec_FifteenTiers.md §5.2. Chain-gated:
    /// only `animal.` chains move; sub-object, supply, material, toolbox,
    /// currency, superpower and Parallel Board chains keep their tiers.
    ///
    /// Expects the current save shapes (order `lines`, daily-task `lines`), so
    /// task 3 must run it after `collapseOrdersIntoBaskets` and
    /// `resetDailyChallengesForHandIn`. **Not called yet** (see above).
    static func expandAnimalTiersForFifteenTierChains(_ json: inout [String: Any]) {

        func isAnimal(_ chainID: Any?) -> Bool {
            (chainID as? String)?.hasPrefix("animal.") ?? false
        }

        /// Any dict with `chainID` + `tier` (BoardItem, OrderLine, DailyTaskLine, store slot).
        func expand(_ dict: inout [String: Any]) {
            guard isAnimal(dict["chainID"]), let tier = dict["tier"] as? Int else { return }
            dict["tier"] = expandedAnimalTier(tier)
        }

        func expandArray(_ key: String) {
            guard var array = json[key] as? [Any] else { return }
            for i in array.indices {
                guard var dict = array[i] as? [String: Any] else { continue }
                expand(&dict)
                array[i] = dict
            }
            json[key] = array
        }

        /// An AdoptionOrder dict: its lines, and any animal `.boardItem` reward.
        func expandOrder(_ order: inout [String: Any]) {
            if var lines = order["lines"] as? [[String: Any]] {
                for j in lines.indices { expand(&lines[j]) }
                order["lines"] = lines
            }
            if var rewards = order["rewards"] as? [[String: Any]] {
                for k in rewards.indices {
                    guard isAnimal(rewards[k]["payloadID"]),
                          let tier = rewards[k]["payloadTier"] as? Int else { continue }
                    rewards[k]["payloadTier"] = expandedAnimalTier(tier)
                }
                order["rewards"] = rewards
            }
        }

        // Board
        if var board = json["board"] as? [[[String: Any]]] {
            for r in board.indices {
                for c in board[r].indices {
                    guard var item = board[r][c]["item"] as? [String: Any] else { continue }
                    expand(&item)
                    board[r][c]["item"] = item
                }
            }
            json["board"] = board
        }

        // Item arrays
        expandArray("inventory")
        expandArray("powerUpInventory")
        expandArray("pouchItems")
        expandArray("dogTagStoreSlots")   // price left as stored; the slot refreshes daily

        // Pending material lots (chain-gated, so a no-op in practice)
        if var lots = json["pendingMaterialLots"] as? [[[String: Any]]] {
            for l in lots.indices { for i in lots[l].indices { expand(&lots[l][i]) } }
            json["pendingMaterialLots"] = lots
        }

        // Orders, including the urgent order
        if var orders = json["adoptionOrders"] as? [[String: Any]] {
            for i in orders.indices { expandOrder(&orders[i]) }
            json["adoptionOrders"] = orders
        }
        if var urgent = json["urgentOrder"] as? [String: Any] {
            expandOrder(&urgent)
            json["urgentOrder"] = urgent
        }

        // Quests: reachTier {"_0": "animal", "tier": N, "count": C}; supply goals stay
        if var quests = json["activeQuests"] as? [Any] {
            for i in quests.indices {
                guard var quest = quests[i] as? [String: Any],
                      var goal  = quest["goal"] as? [String: Any],
                      var reach = goal["reachTier"] as? [String: Any],
                      (reach["_0"] as? String) == "animal",
                      let tier  = reach["tier"] as? Int else { continue }
                reach["tier"] = expandedAnimalTier(tier)
                goal["reachTier"] = reach
                quest["goal"] = goal
                quests[i] = quest
            }
            json["activeQuests"] = quests
        }

        // Daily hand-in tasks (v40 shape: lines)
        if var tasks = json["dailyChallenges"] as? [[String: Any]] {
            for i in tasks.indices {
                guard var lines = tasks[i]["lines"] as? [[String: Any]] else { continue }
                for j in lines.indices { expand(&lines[j]) }
                tasks[i]["lines"] = lines
            }
            json["dailyChallenges"] = tasks
        }

        // Scalars
        if let deepest = json["deepestUnlockedTier"] as? Int {
            json["deepestUnlockedTier"] = expandedAnimalTier(deepest)
        }
        // Only when the wall was on an animal chain (the v28 remap did not check).
        if var commerce = json["commerce"] as? [String: Any],
           isAnimal(commerce["lastWallChainID"]),
           let tier = commerce["lastWallTier"] as? Int {
            commerce["lastWallTier"] = expandedAnimalTier(tier)
            json["commerce"] = commerce
        }
    }

    /// v26 → v27: economy correction (Phase 2).
    ///
    /// `BoardItem` gains an optional `rarity` naming the effect a completed
    /// sub-object carries. Saved top-tier sub-objects predate the roll, so they are
    /// assigned `.speed` — the most common outcome — rather than re-rolled, which
    /// would retroactively hand some players a rare effect they never earned.
    ///
    /// `deepestUnlockedTier` seeds from the deepest animal tier actually present in
    /// the save, so existing players don't start recirculation from zero.
    private static func migrateV26toV27(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        var deepestSeen = 0

        /// Stamps Speed Burst onto a completed sub-object and tracks the deepest animal tier.
        func patch(_ item: inout [String: Any]) {
            guard let chainID = item["chainID"] as? String,
                  let tier = item["tier"] as? Int else { return }
            if chainID.hasPrefix("animal.") {
                deepestSeen = max(deepestSeen, tier)
            } else if chainID.hasPrefix("subobject."),
                      tier >= subObjectTopTier,
                      item["rarity"] == nil {
                item["rarity"] = SubObjectRarity.speed.rawValue
            }
        }

        if var board = json["board"] as? [[[String: Any]]] {
            for r in board.indices {
                for c in board[r].indices {
                    guard var item = board[r][c]["item"] as? [String: Any] else { continue }
                    patch(&item)
                    board[r][c]["item"] = item
                }
            }
            json["board"] = board
        }

        if var inventory = json["inventory"] as? [Any] {
            for i in inventory.indices {
                guard var item = inventory[i] as? [String: Any] else { continue }
                patch(&item)
                inventory[i] = item
            }
            json["inventory"] = inventory
        }

        json["deepestUnlockedTier"] = deepestSeen
        return finishMigration(&json, from: 26)
    }

    /// v17 → v18 migration: animal chains shrunk from 10 tiers (0=stray … 9=ambassador)
    /// to 9 tiers (0=rescued … 8=ambassador). Shift every stored animal tier index
    /// down by 1 (clamped at 0) so saved items, orders, and quest goals remain valid.
    private static func migrateV17toV18(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // Decrement the tier of a single BoardItem dict if it belongs to an animal chain.
        func shiftAnimalTier(_ item: inout [String: Any]) {
            guard let chainID = item["chainID"] as? String,
                  chainID.hasPrefix("animal."),
                  let tier = item["tier"] as? Int else { return }
            item["tier"] = max(0, tier - 1)
        }

        // ── Board cells ──────────────────────────────────────────
        if var board = json["board"] as? [[[String: Any]]] {
            for row in board.indices {
                for col in board[row].indices {
                    if var item = board[row][col]["item"] as? [String: Any] {
                        shiftAnimalTier(&item)
                        board[row][col]["item"] = item
                    }
                }
            }
            json["board"] = board
        }

        // ── Player inventory ─────────────────────────────────────
        if var inventory = json["inventory"] as? [Any] {
            for i in inventory.indices {
                if var item = inventory[i] as? [String: Any] {
                    shiftAnimalTier(&item)
                    inventory[i] = item
                }
            }
            json["inventory"] = inventory
        }

        // ── Tool inventory (no animal items expected, but guard anyway) ──
        if var toolInventory = json["toolInventory"] as? [Any] {
            for i in toolInventory.indices {
                if var item = toolInventory[i] as? [String: Any] {
                    shiftAnimalTier(&item)
                    toolInventory[i] = item
                }
            }
            json["toolInventory"] = toolInventory
        }

        // ── Adoption orders ──────────────────────────────────────
        // wantedChainID / wantedTier pair: shift if it's an animal chain.
        if var orders = json["adoptionOrders"] as? [[String: Any]] {
            for i in orders.indices {
                if let chainID = orders[i]["wantedChainID"] as? String,
                   chainID.hasPrefix("animal."),
                   let tier = orders[i]["wantedTier"] as? Int {
                    orders[i]["wantedTier"] = max(0, tier - 1)
                }
            }
            json["adoptionOrders"] = orders
        }

        // ── Active quests & daily challenges ────────────────────
        // QuestGoal.reachTier encodes as: {"reachTier": {"_0": "animal", "tier": N, "count": C}}
        // Only shift when the category is "animal"; supply tiers are unchanged.
        func shiftQuestGoals(_ questArray: inout [Any]) {
            for i in questArray.indices {
                guard var quest = questArray[i] as? [String: Any],
                      var goal  = quest["goal"] as? [String: Any],
                      var reach = goal["reachTier"] as? [String: Any],
                      (reach["_0"] as? String) == "animal",
                      let tier  = reach["tier"] as? Int else { continue }
                reach["tier"] = max(0, tier - 1)
                goal["reachTier"] = reach
                quest["goal"] = goal
                questArray[i] = quest
            }
        }

        if var quests = json["activeQuests"] as? [Any] {
            shiftQuestGoals(&quests); json["activeQuests"] = quests
        }
        if var challenges = json["dailyChallenges"] as? [Any] {
            shiftQuestGoals(&challenges); json["dailyChallenges"] = challenges
        }

        return finishMigration(&json, from: 17)
    }

    /// v20 → v21: replace slot-based toolInventory with materialCounts accumulator.
    /// Salvages any .material BoardItems from the old toolInventory into per-tier counts.
    /// Board-level material items and pending toolbox lots are cleared.
    private static func migrateV20toV21(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // Build materialCounts from any .material items in the old toolInventory.
        var wood   = Array(repeating: 0, count: 6)
        var metal  = Array(repeating: 0, count: 6)
        var cement = Array(repeating: 0, count: 6)

        if let old = json["toolInventory"] as? [Any] {
            for entry in old {
                guard let item = entry as? [String: Any],
                      let chainID = item["chainID"] as? String,
                      let tier = item["tier"] as? Int,
                      tier >= 0 && tier <= 5 else { continue }
                switch chainID {
                case ContentRegistry.woodChainID:   wood[tier]   += 1
                case ContentRegistry.metalChainID:  metal[tier]  += 1
                case ContentRegistry.cementChainID: cement[tier] += 1
                default: break
                }
            }
        }

        // Cascade each chain so tier-5 counts reflect completed materials.
        func cascade(_ counts: inout [Int]) {
            for t in 0..<5 { while counts[t] >= 2 { counts[t] -= 2; counts[t+1] += 1 } }
        }
        cascade(&wood); cascade(&metal); cascade(&cement)

        json["materialCounts"] = [
            ContentRegistry.woodChainID:   wood,
            ContentRegistry.metalChainID:  metal,
            ContentRegistry.cementChainID: cement
        ]
        json.removeValue(forKey: "toolInventory")
        json["pendingMaterialLots"] = []          // clear mid-session queued lots

        return finishMigration(&json, from: 20)
    }

    /// v21 → v22: additive migration — injects an empty pityStates dict so the field
    /// decodes cleanly on saves that predate the 15-tier chain expansion.
    private static func migrateV21toV22(_ data: Data) -> GameState? {
        return migrateByInjecting(from: 21, defaults: ["pityStates": [:]], into: data)
    }

    /// v22 → v23: pityStates type changed from [String:Int] to [String:PityState].
    /// Any saved Int-valued pity counters are discarded; the field resets to [:].
    /// (In practice pityStates was always empty in v22 — pity logic was not yet wired.)
    private static func migrateV22toV23(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        // Overwrite (or inject) pityStates with an empty dict safe for [String: PityState].
        json["pityStates"] = [String: Any]()
        return finishMigration(&json, from: 22)
    }

    /// v23 → v24: adds all Superpower System fields (purely additive — all have Swift defaults).
    private static func migrateV23toV24(_ data: Data) -> GameState? {
        return migrateByInjecting(from: 23, defaults: [
            "unlockedSuperpowerSpecies": [String](),
            "superpowerCooldownEnds":    [String: Double](),
            "lagomorphMergeCount":       0,
            "lastMergeTimestamp":        0.0,
            "lastMergedSpeciesRaw":      NSNull(),
            "equineSprintRemaining":     0.0,
            "pouchItems":               [NSNull(), NSNull()],
            "pouchExpiryTimestamp":      0.0,
        ], into: data)
    }

    /// v24 → v25: AdoptionOrder's three fixed reward fields (rewardDogTags,
    /// rewardCoins, rewardCardPack) collapse into a single `rewards: [OrderReward]`
    /// list (Phase 1, Task 1.1). Structural, not additive — the old keys are removed
    /// so the field doesn't linger as unused JSON.
    ///
    /// `commerce` (Phase 1, Task 1.4) is a separate persisted addition landing in a
    /// later v25→v26 migration — not touched here.
    private static func migrateV24toV25(_ data: Data) -> GameState? {
        guard var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        if var orders = json["adoptionOrders"] as? [[String: Any]] {
            for i in orders.indices {
                var rewards: [[String: Any]] = []
                if let tags = orders[i]["rewardDogTags"] as? Int, tags > 0 {
                    rewards.append(["kind": "dogTags", "amount": tags])
                }
                if let coins = orders[i]["rewardCoins"] as? Int, coins > 0 {
                    rewards.append(["kind": "coins", "amount": coins])
                }
                // CardPackType is a String-rawValue enum with no custom encode(to:),
                // so it encodes as a plain JSON string — verified against a real v24
                // save (rewardCardPack: "star1"), not just the struct definition.
                if let pack = orders[i]["rewardCardPack"] as? String {
                    rewards.append(["kind": "cardPack", "amount": 1, "payloadID": pack])
                }
                orders[i]["rewards"] = rewards
                orders[i].removeValue(forKey: "rewardDogTags")
                orders[i].removeValue(forKey: "rewardCoins")
                orders[i].removeValue(forKey: "rewardCardPack")
            }
            json["adoptionOrders"] = orders
        }

        return finishMigration(&json, from: 24)
    }

    /// v25 → v26: adds `commerce: PlayerCommerceState` (purely additive — every field
    /// has a Swift default; only the four non-Optional fields need explicit JSON values,
    /// since synthesized Decodable already treats Optional stored properties as absent-ok).
    private static func migrateV25toV26(_ data: Data) -> GameState? {
        return migrateByInjecting(from: 25, defaults: [
            "commerce": ["purchaseCount": 0, "totalSpendMicros": 0,
                         "wallEventsTotal": 0, "hasReachedFirstWall": false],
        ], into: data)
    }

    /// Picks the snapshot with the later `lastActiveDate` (the device that played
    /// most recently). Either argument may be nil.
    private static func mostRecent(_ a: GameState?, _ b: GameState?) -> GameState? {
        switch (a, b) {
        case let (x?, y?):
            return (y.lastActiveDate ?? .distantPast) > (x.lastActiveDate ?? .distantPast) ? y : x
        case let (x?, nil): return x
        case let (nil, y?): return y
        default:            return nil
        }
    }

    // MARK: Local file IO (atomic writes)

    private static func writeLocal(_ data: Data) {
        ensureFolder()
        do { try data.write(to: mainFileURL, options: .atomic) }
        catch { assertionFailure("GameStore: writeLocal failed — \(error)") }
    }
    private static func writeBackup(_ data: Data) {
        ensureFolder()
        try? data.write(to: backupFileURL, options: .atomic)
    }
    private static func recoverFromBackup() -> GameState? {
        guard let data = try? Data(contentsOf: backupFileURL),
              let state = readValid(data) else { return nil }
        writeLocal(data)   // restore the main file from the good backup
        return state
    }
    private static func ensureFolder() {
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
    }

    // MARK: iCloud (NSUbiquitousKeyValueStore)

    // TODO (pre-launch, iCloud setup): the sync code below is wired and ready, but
    // NSUbiquitousKeyValueStore only actually syncs once the capability is provisioned.
    // To activate cross-device save sync:
    //   1. Xcode → PawSanctuary target → Signing & Capabilities → + Capability →
    //      iCloud → check "Key-value storage". (This provisions the
    //      com.apple.developer.ubiquity-kvstore-identifier entitlement automatically —
    //      do it via the UI, not by hand-editing the project, so signing stays valid.)
    //   2. Ensure the test device/account is signed into iCloud.
    // Until then these calls are harmless no-ops and the game runs on local storage.
    private static func writeCloud(_ data: Data) {
        guard isCloudAvailable else { return }
        NSUbiquitousKeyValueStore.default.set(data, forKey: cloudKey)
        NSUbiquitousKeyValueStore.default.synchronize()
    }
}
