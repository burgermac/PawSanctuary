//
//  MergeBoardViewModel.swift
//  PawSanctuary
//
//  The game's central orchestrator. It owns the board grid, coordinates cross-domain
//  operations (rewards, board placement, etc.), and holds references to the five
//  focused sub-coordinators:
//
//    • KibbleEngine       — kibble/dog-tags, regen, rewarded ads
//    • InventoryStore     — animal/tool/producer storage
//    • QuestCoordinator   — quests, daily challenges, spotlight, login
//    • AdoptionBoard      — adoption order generation, timers, fulfillment
//    • PlayerProgression  — level, XP, unlocked chains, spawn multiplier
//
//  Forwarding computed properties preserve every existing view call site so no view
//  code needs to change. SwiftUI's @Observable propagates tracking through computed
//  property getters, so `viewModel.kibble` correctly re-renders when
//  `kibbleEngine.kibble` changes.
//

import SwiftUI
import Observation
import AudioToolbox

// ============================================================
// MARK: - TOAST
// ============================================================

/// A single transient message shown in the toast overlay.
/// All toast-like notifications (board full, inventory full, reward confirmations, etc.)
/// flow through a single queue so none can silently cancel another.
struct Toast: Identifiable, Equatable {
    enum Kind: Equatable {
        // `canMerge` names the way out: with merge-gated row unlocking (C-1), a full
        // board with no mergeable pair is a genuine deadlock, not just a nudge to
        // spawn less — so the message must point at whichever exit actually works.
        case boardFull(canMerge: Bool)
        // Storage has no sell/discard action anywhere (see InventoryScreen.swift —
        // every tab's only button is "Place on Board" / "Return to Board"), so the
        // board is the sole place anything ever leaves the game. A full inventory
        // is only ever unstuck by making board room first, exactly like boardFull.
        case inventoryFull(canMerge: Bool)
        case info(String)   // daily-challenge bonus, spotlight reward, pass/loyalty claim, etc.
    }

    let id: UUID = UUID()
    let kind: Kind

    var message: String {
        switch kind {
        case .boardFull(let canMerge):
            return canMerge
                ? "Board is Full — merge a matching pair to make room"
                : "Board is Full — sell an animal to make room"
        case .inventoryFull(let canMerge):
            return canMerge
                ? "Inventory Full — merge a matching pair on the board to make room"
                : "Inventory Full — sell an animal on the board to make room"
        case .info(let s):   return s
        }
    }

    /// Colour family that matches the semantic weight of the message.
    var color: Color {
        switch kind {
        case .boardFull:     return Color(red: 0.3, green: 0.4, blue: 0.6)
        case .inventoryFull: return Color(red: 0.7, green: 0.3, blue: 0.2)
        case .info:          return Color(red: 0.2, green: 0.5, blue: 0.7)
        }
    }

    static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
}

// ============================================================
// MARK: - RETIRABLE PRODUCER
// ============================================================

// ============================================================
// MARK: - AMBASSADOR TRIO EXCHANGE
// ============================================================

/// Represents three Ambassador-tier tiles of the same species on the board
/// that can be exchanged together for a coin bonus.
struct ExchangeableTrio: Identifiable {
    let species: AnimalSpecies
    /// The board positions of the three tiles to be removed on claim.
    let positions: [GridPosition]
    var id: String { species.rawValue }
}

// Board state snapshot for Nine Lives undo (session-only, not persisted).
struct BoardSnapshot {
    let board: [[BoardCell]]
    let inventory: [BoardItem?]
}

/// Appends `id`, then evicts from the front until `ids` is back at `cap` —
/// keeps `GameState.claimedTradeIDs` from growing unbounded (TODO.md PERF-05)
/// while still remembering the most recent trades, which is all the dedup
/// guard in `claimIncomingTrade` actually needs.
func appendCapped(_ id: UUID, to ids: [UUID], cap: Int) -> [UUID] {
    var result = ids
    result.append(id)
    if result.count > cap { result.removeFirst(result.count - cap) }
    return result
}

// ============================================================
// MARK: - VIEW MODEL
// ============================================================

@Observable
@MainActor
class MergeBoardViewModel {

    // MARK: Sub-coordinators

    let kibbleEngine  = KibbleEngine()
    let inventoryStore = InventoryStore()
    let quests        = QuestCoordinator()
    let adoptionBoardCoordinator = AdoptionBoard()
    let progression   = PlayerProgression()
    let dogTagStore   = DogTagStore()
    let progressTrack = ProgressTrack()
    let boardState    = BoardStateManager()

    /// The active Parallel Board event's coordinator, or `nil` when none is
    /// running (Phase 6b, Task 3.7). Unlike the `let` sub-coordinators above,
    /// this one is created/torn down by `checkEventLifecycle()` as
    /// `ParallelBoardEventRegistry.activeEvent` changes — it shares this
    /// view model's own `progressTrack` (a genuine drop-in reuse, §3.5), so
    /// event tokens persist through the normal `ProgressTrack` mechanism
    /// even though the coordinator instance itself does not survive a
    /// relaunch — see `parallelBoardState` in `GameStore.swift` for how its
    /// board/energy are separately persisted and restored.
    var activeParallelBoardEvent: ParallelBoardCoordinator?

    /// A saved Parallel Board that no coordinator is running. `apply(_:)`
    /// stages a loaded save's `parallelBoardState` here, and
    /// `checkEventLifecycle()` either restores it into the matching event's
    /// coordinator or, while its id is unknown or not over, keeps it so the
    /// next save still carries it (Spec_RemoteEventData.md §5.5).
    @ObservationIgnored private var heldParallelBoardState: ParallelBoardSaveState?

    /// A saved Kibble Drive that is not running but may not be dropped yet
    /// (§5.5). Kept apart from `kibbleDrive`, which being non-nil means a
    /// Drive is running: a held one earns, shows and sells nothing.
    @ObservationIgnored private var heldKibbleDrive: KibbleDriveState?

    /// Started events' frozen definitions, by event id (§5.5), kept by
    /// `checkEventLifecycle()` and persisted in `GameState.eventPins`.
    @ObservationIgnored private(set) var eventPins: [String: EventPin] = [:]

    // MARK: Board state

    var rows = boardRows   // always 9 — fixed board size
    let cols = 7
    /// Forwards to `boardState` (Phase B, BoardStateManager extraction — see
    /// specs/BoardStateManager_Extraction_Plan.md). Kept as a computed
    /// passthrough rather than moving callers, so none of this file's ~40
    /// direct `board[...]` sites needed to change — same technique already
    /// used below for `kibble`/`dogTags` forwarding to `kibbleEngine`.
    var board: [[BoardCell]] {
        get { boardState.board }
        set {
            boardState.board = newValue
            // Nine Lives can only undo if nothing else has touched the board since
            // the merge — any other mutation invalidates the pending snapshot, so a
            // whole-board revert can't be used to keep an intervening action's
            // rewards (e.g. selling something) while also undoing an unrelated merge.
            preMoveSnapshot = nil
        }
    }
    var score: Int = 0
    var animatingCell: GridPosition? = nil
    var rescueCount: Int = 0
    var ambassadors: Int = 0
    var mergeCount: Int = 0
    /// Progress toward the standing "collect 3 fully merged animals → 500 coins" quest.
    var ambassadorQuestProgress: Int = 0
    /// Queued material lots — each array is the contents of one pending toolbox tile.
    var pendingMaterialLots: [[BoardItem]] = []
    var newlyUnlockedCell: GridPosition? = nil
    var showUnlockBanner = false
    /// Set on launch when a pre-existing save was too old to migrate (QA-08) — the game
    /// starts fresh, but the player should be told why rather than silently losing progress.
    var showIncompatibleSaveAlert = false
    var incompatibleSaveVersion: Int? = nil
    /// Bumped each time the unlock banner is shown; a dismiss Task only hides the banner
    /// if this still matches the generation it captured, so a second unlock within the
    /// first banner's dismiss window doesn't get cut off early (QA-07).
    private var unlockBannerGeneration = 0
    var draggingFrom: GridPosition? = nil
    var selectedCell: GridPosition? = nil
    /// Index into `inventoryStore.powerUpInventory` of the power-up the player has selected
    /// to apply to the next tapped family spawner. Nil when no power-up is selected.
    var selectedPowerUpSlot: Int? = nil

    // Ambassador celebration banner
    var showAmbassadorBanner  = false
    var ambassadorBannerChainID: ChainID = ContentRegistry.animalChainID(.dog)
    /// See `unlockBannerGeneration` — same stale-dismiss guard, applied to this banner.
    private var ambassadorBannerGeneration = 0

    // Sanctuary Pass
    var isPassActive: Bool = false
    var passLastClaimDate: Date? = nil

    // Loyalty Club
    var loyaltyClubDayIndex: Int = 0
    var loyaltyClubLastClaimDate: Date? = nil
    var loyaltyClubStreak: Int = 0

    // Events
    var eventProgress: EventProgress = EventProgress()

    /// Event IDs whose Event Pass paid lane has been purchased (Phase 6b,
    /// Pass). Per-event, not global. See specs/Spec_Phase6b_Pass.md §3.2.
    var passUnlockedEventIDs: Set<String> = []

    /// The event an Event Pass purchase was started for, captured at the
    /// moment the buy button was tapped — not persisted, lives only for the
    /// duration of one purchase flow. `applyPurchase` used to read
    /// `activeEvents.first?.id` only after the async StoreKit purchase resolved,
    /// which can be arbitrarily later (the purchase-sheet confirmation is a
    /// real, unbounded wait): if the active event's window closed in that
    /// gap, the transaction still finalized (`StoreManager.grantIfNew` calls
    /// `tx.finish()` unconditionally) but the unlock was silently dropped —
    /// charged, nothing granted. `applyPurchase` now prefers this captured
    /// value and falls back to `activeEvents.first?.id` only for a grant that
    /// arrives with no matching button tap in this session (e.g. a
    /// transaction StoreKit redelivers via `listenForTransactions()` after a
    /// relaunch) — there's no better answer available in that case either.
    var pendingEventPassEventID: String?

    /// The rung a Reward Ladder purchase was started for, captured at the
    /// moment the buy button was tapped — not persisted, lives only for the
    /// duration of one purchase flow. Same time-of-check/time-of-use gap
    /// pendingEventPassEventID exists to close (see its doc comment): the
    /// StoreKit purchase-sheet confirmation is a genuinely unbounded wait, and
    /// `progressTrack.progress(trackID:)` could advance again in that window
    /// (e.g. a second purchase started and finished first) before this one
    /// resolves. `applyPurchase` prefers this captured value and falls back to
    /// a live re-read of `progress(trackID:) + 1` only for a grant with no
    /// matching button tap this session (e.g. a transaction StoreKit
    /// redelivers via `listenForTransactions()` after a relaunch) — there's no
    /// better answer available in that case either. See
    /// specs/Spec_Phase6b_RewardLadder.md §3.1.
    var pendingRewardLadderRung: Int?

    /// The Drive a Kibble Drive purchase was started for, captured when the
    /// buy button was tapped — not persisted, lives only for one purchase
    /// flow. The same time-of-check/time-of-use gap `pendingEventPassEventID`
    /// exists to close, and it bites harder here: a Drive window is only three
    /// days (§3.3) and **forfeits on close** (§6c), so a purchase-sheet
    /// confirmation straddling the boundary would otherwise flip `purchased`
    /// on whatever Drive came next — or on none at all, leaving the player
    /// charged with nothing unlocked. `applyPurchase` prefers this captured
    /// value and refuses the grant outright if it no longer matches the
    /// running Drive, rather than falling back to "whatever is active now"
    /// the way `eventPass` does: for a per-event unlock that expires, guessing
    /// wrong means unlocking an event the player did not buy.
    var pendingKibbleDriveEventID: String?

    /// Trade IDs already granted via `claimIncomingTrade` — see GameState.claimedTradeIDs.
    var claimedTradeIDs: [UUID] = []
    /// Cap for `claimedTradeIDs` (TODO.md PERF-05). Generous relative to the
    /// 5/day send throttle (`maxDailyCardSends`) — comfortably covers weeks of
    /// even heavy receiving, far more than any real CloudKit confirmation delay.
    private let maxClaimedTradeIDs = 200

    var activeEvents: [EventDefinition] { EventRegistry.activeEvents }

    /// Rider providers currently registered, one per active event ID —
    /// tracked so `checkEventLifecycle()` can unregister each by identity
    /// when its event ends or drops out of `activeEvents`. Not persisted;
    /// re-derived every launch. Keyed by event ID rather than a single
    /// optional so multiple concurrently-active events (Spec_Phase6c) each
    /// keep earning tokens independently — before this, only one event's
    /// rider could ever be registered at a time.
    private var activeEventRiderProviders: [String: EventTokenRiderProvider] = [:]

    // Invite-a-friend
    var inviteProgress: InviteProgress = InviteProgress()

    // Game Center state (not persisted — re-derived each launch)
    var gcIsAuthenticated = false
    /// Q23: starts from `cardTradingEnabled`; settable so tests can run both states.
    @ObservationIgnored var isCardTradingEnabled = cardTradingEnabled
    /// Seam so tests can see whether sign-in is asked for without calling GameKit.
    @ObservationIgnored var gameCenterAuthenticator: (@escaping (String, String) -> Void) -> Void = { onAuthenticated in
        authenticateGameCenter(onAuthenticated: onAuthenticated)
    }
    var gcLocalPlayerID = ""
    var gcLocalPlayerAlias = ""
    var gcFriends: [GameCenterFriend] = []
    var gcIsLoadingFriends = false
    /// Re-entrancy guard for `refreshIncomingTrades()` — separate from
    /// `gcIsLoadingFriends`, which only covers the friends-load half of that
    /// function. Concurrent callers (view-appear `.task` racing a manual
    /// Refresh tap) must not each independently fetch/filter/append, or the
    /// same new trade lands in `pendingIncomingTrades` twice.
    @ObservationIgnored private var isRefreshingIncomingTrades = false

    // Toast queue — single source of truth for all transient messages.
    // Each pending toast is identified by UUID so auto-dismiss Tasks can't
    // accidentally cancel a later toast that was enqueued after them.
    private(set) var toastQueue: [Toast] = []
    var currentToast: Toast? { toastQueue.first }

    // Daily login
    var showLoginReward: Bool = false
    var loginStreakDay: Int = 1

    // Sanctuary map
    var completedAreaIDs: [String] = []
    var showMap: Bool = false
    var showAreaBuiltBanner: Bool = false
    var areaBuiltBannerTitle:  String = ""
    var areaBuiltBannerDetail: String = ""
    /// See `unlockBannerGeneration` — same stale-dismiss guard, applied to this banner.
    private var areaBuiltBannerGeneration = 0

    // Coins & weekly/monthly goal system
    var coins: Int = 0
    var coinsEarnedThisWeek: Int = 0
    /// Piggy bank fill (Gap_Analysis_Round2 3.4) — see `earnCoins` and `crackPiggyBank`.
    var piggyBankCoins: Int = 0
    /// Free chest cooldown (Gap_Analysis_Round2 3.6) — see `claimOrSkipFreeChest`.
    var freeChestReadyAt: Date = .distantPast
    var weeklyGoalBronzeClaimed: Bool = false
    var weeklyGoalSilverClaimed: Bool = false
    var weeklyGoalGoldClaimed: Bool = false
    var lastWeeklyGoalReset: Date? = nil
    var weeklyGoldCompletions: Int = 0
    var monthlyGoalClaimed: Bool = false
    var lastMonthlyGoalReset: Date? = nil
    /// Care Points banked this week — the task-completion pool (§4). Reset on
    /// the same weekly boundary as the coin goal, in `checkWeeklyGoalReset`.
    var carePointsThisWeek: Int = 0

    /// The running Kibble Drive's state (`Spec_KibbleDrive_Draft.md`), or
    /// `nil` when none is scheduled — which is the normal case, since the
    /// Drive runs on a ~4-week cadence. Fed by `awardCarePoints`; see there
    /// for why it is credited rather than transferred, and why accrual is not
    /// gated on purchase.
    ///
    /// Deliberately **not** reset by `checkWeeklyGoalReset` — see that method.
    var kibbleDrive: KibbleDriveState? = nil
    var claimedCarePointTiers: [Int] = []
    /// Smile points banked toward the next bundle (§2). Cycles on claim rather
    /// than resetting weekly, so it is untouched by `checkWeeklyGoalReset`.
    var smilePointsBanked: Int = 0
    var areaUpgradeLevels: [String: Int] = [:]

    // Card pack collection system
    var cardInventory: [String: Int] = [:]
    var starCount: Int = 0
    var completedAlbumIDs: [String] = []
    /// Collection-level prizes already paid (v46, specs/Spec_AlbumGrandPrize.md),
    /// e.g. "collection.1". Never cleared, not even by the debug reset, so a
    /// reset cannot pay the grand prize twice. See `claimCollectionPrize()`.
    var claimedCollectionPrizeIDs: [String] = []
    /// Tutorial moments already shown or done (`TutorialMoment` raw values,
    /// `Spec_ContextTutorial.md` §6). Unknown ids from a later build are kept.
    var seenTutorialMoments: [String] = []
    var pendingCardPacks: [CardPackType] = []
    var jokerCards: Int = 0
    var rareJokerCards: Int = 0
    var lastOpenedCards: [OpenedCard] = []
    var showCardPackOpening = false
    var showCardAlbum = false
    /// FIFO queue for the "Album Complete!" celebration — a plain single value would
    /// let a second album completing in the same synchronous pass (rare, but possible
    /// from one card claim/pack draw) silently clobber the first before it's ever
    /// rendered. Mirrors the toastQueue pattern below.
    private(set) var albumCompleteQueue: [CardAlbumDefinition] = []
    var showAlbumCompleteCard: CardAlbumDefinition? { albumCompleteQueue.first }

    // Card trading
    var pendingOutgoingTrades: [CardTrade] = []
    var pendingIncomingTrades: [CardTrade] = []
    var cardsSentToday: Int = 0
    var lastCardSendDate: Date? = nil

    // Cached derived state — owned by boardState (BoardStateManager); see `board` above
    var boardIsFull: Bool { boardState.boardIsFull }
    var emptyUnlockedCells: [BoardCell] { boardState.emptyUnlockedCells }
    /// Flattened board — still O(n) per access (not cached), but centralises the
    /// `board.flatMap { $0 }` pattern for call sites that need something other than
    /// empty-unlocked cells (see `emptyUnlockedCells` for the hot path).
    private var flatBoard: [BoardCell] { board.flatMap { $0 } }

    // Pity tracking — keyed by AnimalSpecies.rawValue; persisted via GameState.pityStates.
    var pityStates: [String: PityState] = [:]

    // Superpower system (v24) — persisted fields mirror GameState.
    var unlockedSuperpowerSpecies: [String] = []
    var superpowerCooldownEnds: [String: Double] = [:]
    var lagomorphMergeCount: Int = 0
    var lastMergeTimestamp: Double = 0
    var lastMergedSpeciesRaw: String? = nil
    var equineSprintRemaining: Double = 0
    var pouchItems: [BoardItem?] = [nil, nil]
    var pouchExpiryTimestamp: Double = 0

    // Player commerce state (v26) — persisted field mirrors GameState. Record only;
    // Phase 3 uses this to gate monetization surfaces.
    var commerce: PlayerCommerceState = PlayerCommerceState()

    /// Local play instrumentation (v41). Record-only, never transmitted — see
    /// `PlaytestMetrics`. Every counter exists to check one number
    /// `EconomySimulation` currently has to assume.
    var playtestMetrics: PlaytestMetrics = PlaytestMetrics()

    /// D7 / Phase 3, Task 3.4: gates every monetization surface (the Shop button,
    /// the kibble-refill ladder's ad/exchange/bundle rungs) until the player has
    /// both felt a genuine wall and reached `monetizationUnlockLevel`.
    var isMonetizationUnlocked: Bool {
        commerce.hasReachedFirstWall && progression.playerLevel >= monetizationUnlockLevel
    }

    /// Reward Ladder (Phase 6b, D8) becomes available the instant monetization
    /// itself does — reuses D7's gate exactly rather than a new condition, per
    /// specs/Spec_Phase6b_RewardLadder.md §0/§3.3 (design-authority confirmed
    /// permanent/untimed, no separate trigger). A thin, explicitly-named
    /// wrapper rather than reusing `isMonetizationUnlocked` at every call
    /// site, so a future change to the trigger condition (spec §6) only
    /// touches one place.
    var isRewardLadderAvailable: Bool { isMonetizationUnlocked }

    // Superpower session-only state (not persisted).
    var preMoveSnapshot: BoardSnapshot? = nil
    var leapMode: Bool = false
    var leapSourceCell: GridPosition? = nil
    var showPouchPanel: Bool = false
    var showSuperpowerUnlockBanner: Bool = false
    var superpowerUnlockBannerSpecies: AnimalSpecies? = nil
    /// See `unlockBannerGeneration` — same stale-dismiss guard, applied to this banner.
    private var superpowerBannerGeneration = 0

    @ObservationIgnored nonisolated(unsafe) private var regenTimer: Timer?
    @ObservationIgnored nonisolated(unsafe) private var saveTickCounter: Int = 0
    @ObservationIgnored nonisolated(unsafe) private var cachedActiveBonuses: UpgradeBonus = UpgradeBonus()
    var activeBonuses: UpgradeBonus { cachedActiveBonuses }

    // ============================================================
    // MARK: - FORWARDING COMPUTED PROPERTIES
    // SwiftUI @Observable propagates tracking through computed getters:
    // accessing `viewModel.kibble` registers a dependency on `kibbleEngine.kibble`.
    // ============================================================

    // KibbleEngine forwards
    var kibble: Int {
        get { kibbleEngine.kibble }
        set { kibbleEngine.kibble = newValue }
    }
    var dogTags: Int {
        get { kibbleEngine.dogTags }
        set { kibbleEngine.dogTags = newValue }
    }
    var secondsUntilNextKibble: Int {
        get { kibbleEngine.secondsUntilNextKibble }
        set { kibbleEngine.secondsUntilNextKibble = newValue }
    }
    var adsWatchedToday: Int {
        get { kibbleEngine.adsWatchedToday }
        set { kibbleEngine.adsWatchedToday = newValue }
    }
    var lastAdWatchDate: Date? {
        get { kibbleEngine.lastAdWatchDate }
        set { kibbleEngine.lastAdWatchDate = newValue }
    }
    var isWatchingAd: Bool {
        get { kibbleEngine.isWatchingAd }
        set { kibbleEngine.isWatchingAd = newValue }
    }
    var showKibbleSheet: Bool {
        get { kibbleEngine.showKibbleSheet }
        set { kibbleEngine.showKibbleSheet = newValue }
    }
    var kibbleStatusText: String { kibbleEngine.kibbleStatusText }
    /// The cap regen actually stops at — 150 from level 10, not the flat
    /// `kibbleRegenCap`.
    var effectiveRegenCap: Int { kibbleEngine.effectiveRegenCap }
    /// Whether the kibble bag is still filling. The HUD countdown's only
    /// gate — see `KibbleEngine.isRegenerating` for why it is a named
    /// property rather than a comparison written out at the call site.
    var isKibbleRegenerating: Bool { kibbleEngine.isRegenerating }
    var kibbleDisplayText: String { kibbleEngine.kibbleDisplayText }
    var remainingAdWatches: Int  { kibbleEngine.remainingAdWatches }

    // InventoryStore forwards
    var inventory: [BoardItem?] {
        get { inventoryStore.inventory }
        set { inventoryStore.inventory = newValue }
    }
    var inventoryRow1Unlocked: Bool {
        get { inventoryStore.inventoryRow1Unlocked }
        set { inventoryStore.inventoryRow1Unlocked = newValue }
    }
    var inventoryRow2Unlocked: Bool {
        get { inventoryStore.inventoryRow2Unlocked }
        set { inventoryStore.inventoryRow2Unlocked = newValue }
    }
    var producerStorage: [Int: ProducerTile] {
        get { inventoryStore.producerStorage }
        set { inventoryStore.producerStorage = newValue }
    }
    var overflowProducerStorage: [ProducerTile?] {
        get { inventoryStore.overflowProducerStorage }
        set { inventoryStore.overflowProducerStorage = newValue }
    }
    var showInventory: Bool {
        get { inventoryStore.showInventory }
        set { inventoryStore.showInventory = newValue }
    }
    var selectedInventorySlot: Int? {
        get { inventoryStore.selectedInventorySlot }
        set { inventoryStore.selectedInventorySlot = newValue }
    }
    var selectedProducerLevel: ProducerLevel? {
        get { inventoryStore.selectedProducerLevel }
        set { inventoryStore.selectedProducerLevel = newValue }
    }
    var selectedOverflowProducerSlot: Int? {
        get { inventoryStore.selectedOverflowProducerSlot }
        set { inventoryStore.selectedOverflowProducerSlot = newValue }
    }
    var familySpawnerStorage: [String: ProducerTile] {
        get { inventoryStore.familySpawnerStorage }
        set { inventoryStore.familySpawnerStorage = newValue }
    }
    var selectedFamilySpawnerSpecies: AnimalSpecies? {
        get { inventoryStore.selectedFamilySpawnerSpecies }
        set { inventoryStore.selectedFamilySpawnerSpecies = newValue }
    }
    var inventoryOccupied: Int        { inventoryStore.inventoryOccupied }
    var producerStorageOccupied: Int  { inventoryStore.producerStorageOccupied }
    var inventoryCapacity: Int        { inventoryStore.inventoryCapacity }
    var producerOverflowCapacity: Int { inventoryStore.producerOverflowCapacity }

    // Material accumulator passthroughs
    func completedMaterialCount(chainID: ChainID) -> Int { inventoryStore.completedCount(chainID: chainID) }
    func materialTierCounts(chainID: ChainID) -> [Int]   { inventoryStore.tierCounts(chainID: chainID) }

    // QuestCoordinator forwards
    var activeQuests: [Quest] {
        get { quests.activeQuests }
        set { quests.activeQuests = newValue }
    }
    var dailyChallenges: [DailyChallenge] {
        get { quests.dailyChallenges }
        set { quests.dailyChallenges = newValue }
    }
    var dailyChallengeStreak: Int {
        get { quests.dailyChallengeStreak }
        set { quests.dailyChallengeStreak = newValue }
    }
    var dailyChallengeBonusClaimed: Bool {
        get { quests.dailyChallengeBonusClaimed }
        set { quests.dailyChallengeBonusClaimed = newValue }
    }
    var spotlightChainID: ChainID {
        get { quests.spotlightChainID }
        set { quests.spotlightChainID = newValue }
    }
    var spotlightMergesThisWeek: Int {
        get { quests.spotlightMergesThisWeek }
        set { quests.spotlightMergesThisWeek = newValue }
    }
    var lastSpotlightWeek: Int {
        get { quests.lastSpotlightWeek }
        set { quests.lastSpotlightWeek = newValue }
    }
    var lastDailyChallengeReset: Date? {
        get { quests.lastDailyChallengeReset }
        set { quests.lastDailyChallengeReset = newValue }
    }
    var lastLoginDate: Date? {
        get { quests.lastLoginDate }
        set { quests.lastLoginDate = newValue }
    }
    var loginStreak: Int {
        get { quests.loginStreak }
        set { quests.loginStreak = newValue }
    }
    var loginDayIndex: Int {
        get { quests.loginDayIndex }
        set { quests.loginDayIndex = newValue }
    }
    var loginTotalDays: Int {
        get { quests.loginTotalDays }
        set { quests.loginTotalDays = newValue }
    }
    /// The Total Days milestone today's count lands on, shown beside the day
    /// reward in the Good Morning popup (specs/Spec_TotalDaysTrack.md).
    var loginMilestoneToday: LoginMilestone? { loginMilestone(forTotalDays: loginTotalDays) }
    var spotlightProgressFraction: Double { quests.spotlightProgressFraction }
    var dailyChallengeResetText: String   { quests.dailyChallengeResetText }

    // AdoptionBoard forwards
    var adoptionOrders: [AdoptionOrder] {
        get { adoptionBoardCoordinator.adoptionOrders }
        set { adoptionBoardCoordinator.adoptionOrders = newValue }
    }
    var urgentOrder: AdoptionOrder?        { adoptionBoardCoordinator.urgentOrder }
    var urgentOrderTimeRemaining: Double   { adoptionBoardCoordinator.urgentOrderTimeRemaining }
    var urgentOrderCooldownRemaining: Double { adoptionBoardCoordinator.urgentOrderCooldownRemaining }

    /// Phase 3, Task 3.3 / Phase 5, Task 5.2: what to surface on the kibble-refill
    /// sheet so the player leaves seeing what's unfinished. The urgent order (if
    /// active) takes priority — it's the only order with a real clock. The
    /// persistent slots never expire, so any one of them is equally "nearest";
    /// `timeText` is `nil` for those, telling the footer not to show a countdown.
    var nearestIncompleteOrder: (order: AdoptionOrder, timeText: String?)? {
        if let urgent = urgentOrder, !urgent.isComplete {
            let s = Int(urgentOrderTimeRemaining)
            let text = s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60 > 0 ? "\(s % 60)s" : "")"
            return (urgent, text)
        }
        if let order = adoptionOrders.first(where: { !$0.isClaimed && !$0.isComplete }) {
            return (order, nil)
        }
        return nil
    }

    // PlayerProgression forwards
    var playerLevel: Int {
        get { progression.playerLevel }
        set { progression.playerLevel = newValue }
    }
    var playerXP: Int {
        get { progression.playerXP }
        set { progression.playerXP = newValue }
    }
    var unlockedChainIDs: [ChainID] {
        get { progression.unlockedChainIDs }
        set { progression.unlockedChainIDs = newValue }
    }
    var unlockedProducerShopTiers: Set<ProducerLevel> {
        get { progression.unlockedProducerShopTiers }
        set { progression.unlockedProducerShopTiers = newValue }
    }
    var spawnMultiplier: Int {
        get { progression.spawnMultiplier }
        set { progression.spawnMultiplier = newValue }
    }
    var deepestUnlockedTier: Int {
        get { progression.deepestUnlockedTier }
        set { progression.deepestUnlockedTier = newValue }
    }
    /// Kibble a single spawner tap costs at the current multiplier (= the multiplier).
    /// Excludes per-family modifiers such as Bask, which are applied at the tap site.
    var currentSpawnCost: Int {
        spawnTapCost(forMultiplier: progression.spawnMultiplier)
    }

    /// The real kibble cost of one tap on `species`'s family spawner at the current multiplier,
    /// including per-family modifiers (Bask) — mirrors the cost computation
    /// `activateProducer` applies at the actual tap site, so a caller can
    /// never derive a cost that disagrees with what a tap will charge.
    func spawnerTapCost(species: AnimalSpecies) -> Int {
        let baseCost = currentSpawnCost
        let baskActive = species == .turtle && unlockedSuperpowerSpecies.contains(AnimalSpecies.turtle.rawValue)
        return baskActive ? max(1, baseCost / 2) : baseCost
    }

    /// True when the player can afford to tap `species`'s family spawner right
    /// now, at the current spawn multiplier — the affordance gate for the
    /// producer shimmer (`Spec_BoardAnimation_Draft.md` §5).
    func canAffordSpawnerTap(species: AnimalSpecies) -> Bool {
        return kibbleEngine.kibble >= spawnerTapCost(species: species)
    }
    var showLevelUpBanner: Bool {
        get { progression.showLevelUpBanner }
        set { progression.showLevelUpBanner = newValue }
    }
    var levelUpBannerTitle: String {
        get { progression.levelUpBannerTitle }
        set { progression.levelUpBannerTitle = newValue }
    }
    var levelUpBannerDetail: String {
        get { progression.levelUpBannerDetail }
        set { progression.levelUpBannerDetail = newValue }
    }
    var unlockedAnimalChainIDs: [ChainID]    { progression.unlockedAnimalChainIDs }
    var unlockedSupplyChainIDs: [ChainID]    { progression.unlockedSupplyChainIDs }
    var unlockedMergeableChainIDs: [ChainID] { progression.unlockedMergeableChainIDs }
    var unlockedMultipliers: [Int]           { progression.unlockedMultipliers }
    var xpToNextLevel: Int                   { progression.xpToNextLevel }
    var xpProgressFraction: Double           { progression.xpProgressFraction }
    var isInviteUnlocked: Bool               { progression.isInviteUnlocked }
    var isLoyaltyClubUnlocked: Bool          { progression.isLoyaltyClubUnlocked }

    // MARK: Board-derived computed

    var selectedCellHasProducer: Bool {
        guard let pos = selectedCell,
              pos.row < board.count,
              pos.col < (board.first?.count ?? 0) else { return false }
        return boardState.hasProducer(at: pos)
    }

    /// True when the selected cell holds a mergeable animal item (not a producer, not a toolbox).
    var selectedCellHasAnimalItem: Bool {
        guard let pos = selectedCell,
              pos.row < board.count,
              pos.col < (board.first?.count ?? 0) else { return false }
        guard !boardState.hasProducer(at: pos), let item = boardState.item(at: pos) else { return false }
        return item.chain?.category == .animal
    }

    /// Coin reward for selling an animal at the given tier index (0 = base, 14 = top tier).
    func sellValue(forTier tier: Int) -> Int { animalSellValue(tier: tier) }

    /// What an adoption order would pay for one animal at `tier` — the other half
    /// of the sell decision, shown alongside the sell price (Phase 2c).
    func orderValue(forTier tier: Int) -> Int { orderCoinPayout(tier: tier) }

    var selectedItemInfo: (text: String, chainID: ChainID?)? {
        if let from = draggingFrom {
            // A completed sub-object is cashed in on drop, so say so and show the payout.
            if let item = boardState.item(at: from), let payout = completedSubObjectPayout(item) {
                return ("Drop off-board to collect +\(payout) coins", nil)
            }
            return ("Drag off-board to move to storage", nil)
        }
        guard let pos = selectedCell,
              pos.row < board.count,
              pos.col < (board.first?.count ?? 0) else { return nil }
        if let producer = boardState.producer(at: pos) {
            if producer.level == .familySpawner, let sp = producer.species {
                return ("\(sp.spawnerName) · Tap to rescue \(sp.name) · costs \(currentSpawnCost) kibble · 20% sub-object drop chance", nil)
            }
            if producer.level == .kibbleCrate {
                // Already paid for: no kibble per tap, just a count of what is left.
                return ("\(producer.level.displayName) · Tap to open · free · \(producer.chargesRemaining) left", nil)
            }
            return ("\(producer.level.displayName) · Tap to spawn · costs \(currentSpawnCost) kibble", nil)
        }
        if let item = boardState.item(at: pos), let def = item.def, let chain = item.chain {
            let levelPrefix = chain.category == .animal ? "Level \(item.tier + 1) · " : ""
            let label = levelPrefix + def.name + " " + chain.displayName
            if item.isTopTier {
                // "Ambassador" is the animal top tier's name; other chains just top out.
                let topSuffix = chain.category == .animal ? " · Ambassador — top tier" : " · Top tier"
                return (label + topSuffix, item.chainID)
            }
            let nextName = item.tier + 1 < chain.tiers.count ? chain.tiers[item.tier + 1].name : nil
            if let next = nextName {
                return (label + " · Merge two to reach " + next, item.chainID)
            }
            return (label, item.chainID)
        }
        if !boardState.isUnlocked(at: pos) {
            let unlockTier = boardRowUnlockTiers[pos.row] ?? 99
            return ("Locked · Merge an animal to Level \(unlockTier + 1) to unlock this row", nil)
        }
        return nil
    }

    /// Every creature standing in an unlocked board cell, counted by
    /// (chain, stage) — the live source of truth for daily hand-in tasks
    /// (`Spec_DailyHandInTasks.md` §3) and, since D14, for adoption orders
    /// (`Spec_HeldItemOrders.md` §3.1: what "on the board" means).
    ///
    /// Inventory is deliberately excluded, unlike `ownedItemCounts`: a hand-in
    /// task asks the player to hold the creature *on the board*, and that
    /// board-space pressure is the mechanic. Bubbled items are excluded too —
    /// a creature still encased is not yet the player's to give.
    var boardTaskCensus: [ChainTierKey: Int] {
        var counts: [ChainTierKey: Int] = [:]
        for cell in flatBoard where cell.isUnlocked {
            guard let item = cell.item, item.bubbledAt == nil else { continue }
            counts[ChainTierKey(chainID: item.chainID, tier: item.tier), default: 0] += 1
        }
        return counts
    }

    /// How many of each (chain, tier) the player holds right now — what the chain
    /// viewer's owned-count badges show (`Spec_ChainViewerUpgrades_Draft.md` Task 1).
    ///
    /// Counts items on unlocked board cells **plus** the animal inventory, and
    /// skips bubbled items: a creature still encased is not yet the player's,
    /// the same reasoning as `boardTaskCensus`. Inventory is included, unlike
    /// `boardTaskCensus`, because "what do I have" should count a banked item.
    /// Power-up inventory, materials and producers are other categories and not counted.
    /// Pinned by `ChainViewerOwnedCountTests`.
    ///
    /// Computed once per render by the viewer, not per row, as `dailyTaskHighlights` is.
    var ownedItemCounts: [ChainTierKey: Int] {
        var counts: [ChainTierKey: Int] = [:]
        for cell in flatBoard where cell.isUnlocked {
            guard let item = cell.item, item.bubbledAt == nil else { continue }
            counts[ChainTierKey(chainID: item.chainID, tier: item.tier), default: 0] += 1
        }
        for case let item? in inventory where item.bubbledAt == nil {
            counts[ChainTierKey(chainID: item.chainID, tier: item.tier), default: 0] += 1
        }
        return counts
    }

    /// How a board cell should be tinted for a held-item card
    /// (`Spec_DailyHandInTasks.md` D-B — one colour, two intensities). Shared
    /// by daily hand-in tasks and, since D14, adoption orders
    /// (`Spec_HeldItemOrders.md` §4), so the board has one highlight language.
    enum DailyTaskHighlight {
        /// No open card wants what is in this cell.
        case none
        /// A card wants this creature but is still short of something (muted).
        case wanted
        /// Every slot of a card this cell serves is held — Claim or Deliver (vivid).
        case stocked
    }

    /// Computed once per render pass for the whole board rather than per cell:
    /// each cell would otherwise re-run the census and rescan all three tasks
    /// for itself. Daily tasks only; the board reads `heldItemHighlights`.
    var dailyTaskHighlights: [ChainTierKey: DailyTaskHighlight] {
        let census = boardTaskCensus
        var result: [ChainTierKey: DailyTaskHighlight] = [:]
        for task in dailyChallenges where !task.isClaimed {
            Self.mergeHighlight(task.lines.map(\.key),
                                stocked: task.isStocked(census: census), into: &result)
        }
        return result
    }

    /// Which kind of card a board tile's highlight comes from. It picks the
    /// hue: daily hand-in tasks stay blue, orders follow Travel Town's olive
    /// and lime (`Triage_ModelOnReferences.md` §2.10 (d)).
    enum HeldItemFamily {
        case dailyTask
        case order
    }

    /// One board tile's highlight: how strong, and whose hue.
    struct HeldItemHighlight: Equatable {
        var level: DailyTaskHighlight
        var family: HeldItemFamily
    }

    /// What the board tiles show (`Spec_HeldItemOrders.md` §4): every unclaimed
    /// daily task and every open adoption order (the urgent one included while
    /// its clock runs). A tile wanted by any of them is muted; vivid if any card
    /// it serves is ready. Vivid wins when a tile serves several cards, and the
    /// hue is the winning card's. When both are vivid, or both muted, the
    /// order's green shows. Computed once per render pass for the whole board,
    /// never per cell.
    var heldItemHighlights: [ChainTierKey: HeldItemHighlight] {
        let census = boardTaskCensus
        var result: [ChainTierKey: HeldItemHighlight] = [:]
        for task in dailyChallenges where !task.isClaimed {
            Self.mergeHighlight(task.lines.map(\.key), family: .dailyTask,
                                stocked: task.isStocked(census: census), into: &result)
        }
        for order in adoptionBoardCoordinator.adoptionOrders where !order.isClaimed {
            Self.mergeHighlight(Array(order.wantedCounts.keys), family: .order,
                                stocked: order.isReady(census: census), into: &result)
        }
        if let urgent = adoptionBoardCoordinator.urgentOrder, !urgent.isClaimed {
            Self.mergeHighlight(Array(urgent.wantedCounts.keys), family: .order,
                                stocked: isUrgentOrderDeliverable && urgent.isReady(census: census),
                                into: &result)
        }
        return result
    }

    /// `.stocked` wins: a creature serving one finished card and one unfinished
    /// one should read as "this is ready to hand in." The winner's family is
    /// kept; on a tie of strength, an order's green beats a daily task's blue.
    private static func mergeHighlight(_ keys: [ChainTierKey], family: HeldItemFamily, stocked: Bool,
                                       into result: inout [ChainTierKey: HeldItemHighlight]) {
        let incoming = HeldItemHighlight(level: stocked ? .stocked : .wanted, family: family)
        for key in keys {
            guard let existing = result[key] else { result[key] = incoming; continue }
            if incoming.level == .stocked && existing.level == .wanted {
                result[key] = incoming
            } else if incoming.level == existing.level && family == .order {
                result[key] = incoming
            }
        }
    }

    /// Daily-task-only version of `heldItemHighlights`' merge, for
    /// `dailyTaskHighlights`.
    private static func mergeHighlight(_ keys: [ChainTierKey], stocked: Bool,
                                       into result: inout [ChainTierKey: DailyTaskHighlight]) {
        for key in keys where stocked || result[key] == nil {
            result[key] = stocked ? .stocked : .wanted
        }
    }

    /// Daily tasks still awaiting a claim — what the horizontal lane shows.
    ///
    /// A claimed task has nothing left for the player to do with it: its
    /// creatures are gone, its coins are paid, and the card can only say
    /// "Handed in". Keeping it in the lane pushes the orders — the cards that
    /// *do* still want something — further off screen for the rest of the day.
    /// The day's full set, claimed ones included, stays in the sheet, and the
    /// tray tile still shows the N/3 count.
    var unclaimedDailyTasks: [DailyChallenge] {
        dailyChallenges.filter { !$0.isClaimed }
    }

    func isDailyTaskStocked(_ task: DailyChallenge) -> Bool {
        task.isStocked(census: boardTaskCensus)
    }

    /// One entry per species that has ≥ 3 Ambassador-tier tiles on the unlocked board.
    /// Each entry carries the first three matching cell positions (row-major order).
    /// Cached and recomputed only in `recalcBoardIsFull()` — safe because this depends
    /// solely on board contents, which always route through that recalc after mutation.
    private(set) var exchangeableTrios: [ExchangeableTrio] = []

    private func recalcExchangeableTrios() {
        exchangeableTrios = AnimalSpecies.allCases.compactMap { species in
            let chainID = ContentRegistry.animalChainID(species)
            let positions = flatBoard
                .filter { cell in
                    guard cell.isUnlocked, let item = cell.item else { return false }
                    return item.chainID == chainID && item.isTopTier
                }
                .map(\.position)
            guard positions.count >= 3 else { return nil }
            return ExchangeableTrio(species: species, positions: Array(positions.prefix(3)))
        }
    }

    /// Coins the trio exchange pays: the three tiles' combined sell value plus a
    /// premium, so exchanging always beats selling them one by one (Phase 2c).
    func ambassadorTrioValue(_ trio: ExchangeableTrio) -> Int {
        let chainID = ContentRegistry.animalChainID(trio.species)
        let topTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? animalChainTopTier
        let combined = animalSellValue(tier: topTier) * trio.positions.count
        return Int((Double(combined) * ambassadorTrioExchangeMultiplier).rounded())
    }

    /// Removes three Ambassador tiles of the species from the board and awards the trio bonus.
    func exchangeAmbassadorTrio(_ trio: ExchangeableTrio) {
        let value = ambassadorTrioValue(trio)
        for pos in trio.positions {
            boardState.clearItem(at: pos)
        }
        earnCoins(value)
        recalcBoardIsFull()
        enqueueToast(Toast(kind: .info(
            "\(trio.species.name) Trio exchanged for \(value) coins!"
        )))
        persist()
    }

    var lockedCells: [GridPosition] {
        boardRowUnlockTiers.keys
            .flatMap { row in (0..<cols).map { GridPosition(row: row, col: $0) } }
            .filter { pos in board.indices.contains(pos.row) && !boardState.isUnlocked(at: pos) }
    }
    /// Fraction (0–1) of progress toward unlocking the next locked row by merge tier.
    var unlockProgress: Double {
        guard let nextRow = boardRowUnlockTiers.keys.sorted().first(where: { row in
            board.indices.contains(row) &&
            !boardState.isUnlocked(at: GridPosition(row: row, col: 0))
        }),
              let targetTier = boardRowUnlockTiers[nextRow] else { return 1.0 }
        let prevTier = boardRowUnlockTiers.values.sorted().last(where: { $0 < targetTier }) ?? 0
        let span = Double(targetTier - prevTier)
        let progress = Double(deepestUnlockedTier - prevTier)
        return min(1.0, max(0.0, span > 0 ? progress / span : 1.0))
    }
    var unlockHintText: String {
        guard let nextRow = boardRowUnlockTiers.keys.sorted().first(where: { row in
            board.indices.contains(row) &&
            !boardState.isUnlocked(at: GridPosition(row: row, col: 0))
        }),
              let targetTier = boardRowUnlockTiers[nextRow] else { return "All rows unlocked!" }
        if deepestUnlockedTier >= targetTier { return "Row ready to unlock!" }
        let needed = targetTier - deepestUnlockedTier
        return "Merge an animal to Level \(targetTier + 1) to unlock the next row (\(needed) level\(needed == 1 ? "" : "s") away)"
    }

    var effectiveWeeklyGoldTarget: Int {
        max(weeklyGoalSilverCoins + 1, weeklyGoalGoldCoins - cachedActiveBonuses.weeklyGoldDiscount)
    }
    var weeklyGoalReached: (bronze: Bool, silver: Bool, gold: Bool) {
        (coinsEarnedThisWeek >= weeklyGoalBronzeCoins,
         coinsEarnedThisWeek >= weeklyGoalSilverCoins,
         coinsEarnedThisWeek >= effectiveWeeklyGoldTarget)
    }
    var monthlyGoalWeeksRequired: Int {
        max(1, monthlyGoalWeeksNeeded - cachedActiveBonuses.monthlyWeeksDiscount)
    }
    var monthlyGoalReached: Bool { weeklyGoldCompletions >= monthlyGoalWeeksRequired }
    var adoptionOrderCount: Int  { 4 + cachedActiveBonuses.extraAdoptionSlots }

    var passMultiplier: Double { isPassActive ? passKibbleMultiplier : 1.0 }
    func withPassBonus(_ base: Int) -> Int { Int(Double(base) * passMultiplier) }
    var effectiveAdKibble: Int { isPassActive ? adKibbleReward * 2 : adKibbleReward }

    var canClaimPassDaily: Bool {
        guard isPassActive else { return false }
        guard let last = passLastClaimDate else { return true }
        return !Calendar.current.isDateInToday(last)
    }

    var canClaimLoyaltyClub: Bool {
        guard isLoyaltyClubUnlocked else { return false }
        guard let last = loyaltyClubLastClaimDate else { return true }
        return !Calendar.current.isDateInToday(last)
    }
    var currentLoyaltyReward: LoyaltyReward {
        loyaltyClubCycle[loyaltyClubDayIndex % loyaltyClubCycle.count]
    }

    let maxDailyCardSends = 5

    var remainingDailyTrades: Int {
        if let last = lastCardSendDate, !Calendar.current.isDateInToday(last) {
            return maxDailyCardSends
        }
        return max(0, maxDailyCardSends - cardsSentToday)
    }

    var allDuplicateCards: [(definition: CardDefinition, extraCount: Int)] {
        CardRegistry.allCards.compactMap { def in
            let count = cardInventory[def.id, default: 0]
            guard count > 1 else { return nil }
            return (def, count - 1)
        }
    }

    // MARK: Init

    /// Deliberately trivial. SwiftUI re-evaluates a `@State` property's
    /// default-value expression — i.e. re-runs `MergeBoardViewModel()` — on
    /// every re-render of the owning view, discarding all but the first
    /// result. Anything with side effects (disk I/O, starting a Timer) does
    /// NOT get discarded along with the value, so putting real work here used
    /// to run it in full, on the main thread, every second for the life of
    /// the app — driven by this class's own 1Hz timer tick invalidating the
    /// view that reconstructs it. See `loadGame()` and `MergeBoardView`'s
    /// `.task` call site, which runs exactly once per genuine mount instead.
    init() {}

    @ObservationIgnored private var didLoadGame = false

    /// True once `loadGame()` has fully populated the board and every other
    /// piece of session state. `MergeBoardView` gates all real gameplay
    /// content on this — the board (and quite a bit of the rest of the view
    /// layer, e.g. `lockedCells`) scans `board[r][c]` for `r`/`c` up to
    /// `rows`/`cols`, which already hold their real values before `board`
    /// itself is populated; rendering that content one frame too early is an
    /// out-of-bounds crash, not just an empty frame.
    private(set) var isLoaded = false

    /// Loads the saved game (or starts a fresh one) and boots the live-timer /
    /// quest / order state. Must be called exactly once, after the view has
    /// actually appeared — see the doc comment on `init()` for why this can't
    /// live there.
    ///
    /// `date` is injectable for the same reason `checkEventLifecycle(at:)`
    /// itself is (found reviewing Parallel Board, 18 Aug 2026): its own
    /// production call below always used real `Date()`, so no test could
    /// exercise the parallel-board relaunch-restore path (`apply(_:)` →
    /// `heldParallelBoardState` → `checkEventLifecycle` picking it up)
    /// without waiting for a real active event's actual calendar window —
    /// see `ParallelBoardLifecycleTests.swift`. Only threaded to
    /// `checkEventLifecycle` below; every other date-sensitive call this
    /// function makes (`checkDailyLogin`, weekly/monthly resets, etc.) is
    /// unrelated to this gap and deliberately left on real `Date()`.
    func loadGame(at date: Date = Date()) {
        guard !didLoadGame else { return }
        didLoadGame = true
        let loadedSave: Bool
        if let saved = GameStore.load() {
            loadedSave = true
            apply(saved)
            // The stored-Golden-Ball sweep is NOT called here: it pays coins, and
            // the weekly reset below would zero a payout made before it. See the
            // call after `checkEventLifecycle`.
            if let last = saved.lastActiveDate { applyOfflineProgress(since: last) }
        } else {
            loadedSave = false
            if let oldVersion = GameStore.discardedIncompatibleVersion {
                incompatibleSaveVersion = oldVersion
                showIncompatibleSaveAlert = true
            }
            freshStart()
        }
        mergeLegacyTutorialFlags()
        checkDailyLogin()
        checkDailyChallengeReset()
        updateWeeklySpotlight()
        if quests.activeQuests.isEmpty   { setupQuests() }
        if adoptionBoardCoordinator.adoptionOrders.isEmpty { setupAdoptionOrders() }
        // Self-guarding — no-ops if a save already carries an active/cooling-down
        // urgent order; spawns one for a fresh game or a pre-Task-5.2 save.
        adoptionBoardCoordinator.ensureUrgentOrder(unlockedChainIDs: progression.unlockedAnimalChainIDs,
                                                   playerLevel: progression.playerLevel)
        checkWeeklyGoalReset()
        checkMonthlyGoalReset()
        checkEventLifecycle(at: date)
        // Cash completed Golden Balls an older build left in animal storage
        // (specs/Spec_StoredGoldenBalls.md). After the weekly/monthly resets so
        // its coins count toward the new week rather than being zeroed with the
        // old one; before any player input or board sample. Saved games only: a
        // fresh start has nothing stored. Idempotent, so it needs no flag.
        if loadedSave { sweepStoredGoldenBalls() }
        // Playtest instrumentation (v41). Placed here rather than beside the
        // restore, because at that point a fresh game has no board yet — the
        // first version of this sampled `freshStart` before `buildEmptyBoard`
        // and recorded an empty board, then marked the day sampled so the real
        // one never landed. By this line the board is populated on both paths.
        recordBoardSample()
        startTimer()
        isLoaded = true
        // Game Center auth is opt-in, triggered only from the Card Album (see
        // ensureGameCenterAuthenticated()) — NOT here at launch. It used to run
        // unconditionally for every player on every cold start; on top of the two
        // GameKit bugs fixed in CardTrading.swift (a dropped sign-in view controller,
        // and an unmanaged GKAccessPoint overlay), some Simulator/OS combinations hit
        // a genuine OS-level failure in GameKit's own overlay service ("Could not
        // create endpoint for service name: com.apple.GameOverlayUI.dashboard-service",
        // confirmed via the device log) that hangs the main run loop. Scoping
        // authentication to only the players who actually open the trading UI keeps
        // that residual, environment-level risk away from the other 90%+ of the game
        // that has nothing to do with Game Center.
    }

    private var didAttemptGameCenterAuth = false

    /// Call when a screen that actually needs Game Center (currently: Card Album)
    /// appears. Idempotent — only the first call does anything. Does nothing while
    /// card trading is switched off, because trading is all the album needs it for.
    func ensureGameCenterAuthenticated() {
        guard isCardTradingEnabled, !didAttemptGameCenterAuth else { return }
        didAttemptGameCenterAuth = true
        gameCenterAuthenticator { [weak self] playerID, alias in
            self?.gcIsAuthenticated  = true
            self?.gcLocalPlayerID    = playerID
            self?.gcLocalPlayerAlias = alias
        }
    }

    deinit { regenTimer?.invalidate() }

    // MARK: Fresh game

    private func freshStart() {
        // Task 1.4 (Phase 1) — first-launch timestamp for offer targeting; cannot
        // be backfilled, so it's recorded unconditionally on every fresh install.
        if commerce.firstLaunchDate == nil { commerce.firstLaunchDate = Date() }
        buildEmptyBoard()
        // buildEmptyBoard() sets `board` via the passthrough setter, which does
        // NOT recompute `emptyUnlockedCells` — without this, the spawnAnimal()/
        // placeToolbox() calls below read a stale cache and silently no-op.
        boardState.recalc()
        spawnAnimal(); spawnAnimal(); spawnAnimal()
        let lastUnlockedRow = (0..<boardRows).filter { boardRowUnlockTiers[$0] == nil }.max() ?? 0
        boardState.setProducer(ProducerTile(level: .familySpawner, species: .dog), at: GridPosition(row: lastUnlockedRow, col: 0))
        kibbleEngine.secondsUntilNextKibble = kibbleRegenSecs
        // Give the player a starter toolbox so they can afford their first map area
        // from day one without waiting on quests.
        placeToolbox()
        recalcBoardIsFull()
        setupQuests()
        setupAdoptionOrders()
    }

    /// Ensures at least one Canines family spawner exists on an unlocked cell.
    /// Called after restoring a save to recover boards that lost all producers.
    private func ensureStartingProducer() {
        let hasProducer = flatBoard.contains { $0.producer != nil }
        guard !hasProducer else { return }
        let lastUnlockedRow = (0..<boardRows).filter { boardRowUnlockTiers[$0] == nil }.max() ?? 0
        if let col = (0..<cols).first(where: { boardState.isEmpty(at: GridPosition(row: lastUnlockedRow, col: $0)) }) {
            boardState.setProducer(ProducerTile(level: .familySpawner, species: .dog), at: GridPosition(row: lastUnlockedRow, col: col))
        }
    }

    private func buildEmptyBoard() {
        board = (0..<boardRows).map { row in
            (0..<cols).map { col in freshBoardCell(row: row, col: col) }
        }
        rows = boardRows
    }

    /// A cell for `row`/`col` respecting the row's lock state. Rows listed in
    /// `boardRowUnlockTiers` start locked and pre-seeded with a visible Kibble
    /// cache (Phase 4, Task 4.2) — `checkTierUnlock` only flips `isUnlocked`
    /// when the row unlocks, so the cache just becomes interactive in place.
    private func freshBoardCell(row: Int, col: Int) -> BoardCell {
        guard boardRowUnlockTiers[row] != nil else {
            return BoardCell(position: GridPosition(row: row, col: col), item: nil, isUnlocked: true)
        }
        let tier = lockedRowCacheTier[row] ?? 0
        let cache = BoardItem(chainID: ContentRegistry.kibbleCurrencyChainID, tier: tier)
        return BoardCell(position: GridPosition(row: row, col: col), item: cache, isUnlocked: false)
    }

    func setupQuests() {
        quests.setupQuests(unlockedChainIDs: progression.unlockedChainIDs,
                           playerLevel: playerLevel)
    }

    func setupAdoptionOrders() {
        adoptionBoardCoordinator.setupOrders(count: adoptionOrderCount,
                                             unlockedChainIDs: progression.unlockedAnimalChainIDs,
                                             playerLevel: progression.playerLevel)
        rescheduleRescueExpiring()
    }

    func startTimer() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.timerTick() }
        }
        RunLoop.main.add(t, forMode: .common)
        regenTimer = t
    }

    @MainActor
    private func timerTick() {
        kibbleEngine.tick(bonusPerRegen: cachedActiveBonuses.kibblePerRegen)
        activeParallelBoardEvent?.energy.tick()
        // Equines Sprint: second kibble tick and countdown.
        if equineSprintRemaining > 0 {
            kibbleEngine.tick(bonusPerRegen: cachedActiveBonuses.kibblePerRegen)
            equineSprintRemaining = max(0, equineSprintRemaining - 1)
        }
        let urgentOrderChanged = adoptionBoardCoordinator.tickUrgentOrder(
            unlockedChainIDs: progression.unlockedAnimalChainIDs,
            playerLevel: progression.playerLevel)
        if urgentOrderChanged { rescheduleRescueExpiring() }
        // Producer cooldowns and Speed Burst no longer need a per-tick board
        // write — both are derived live from ProducerTile.readyAt/
        // speedBurstEndsAt (see their doc comments). tickProducers() used to
        // live here, decrementing a stored countdown on every board cell that
        // held a cooling-down producer; since `board` is a plain array on this
        // `@Observable` class, that mutation forced a full 63-cell board
        // re-render every second for as long as any shop producer was cooling
        // down — i.e. most of an active session.
        saveTickCounter = (saveTickCounter + 1) % 5
        if saveTickCounter == 0 { save() }
        updateMergeHint()
        #if DEBUG
        MemoryLog.tick { memoryLogContext() }
        #endif
    }

    #if DEBUG
    /// Board facts recorded beside each memory sample, so a climb can be
    /// matched against what was on screen (`MemoryLog.swift`).
    private func memoryLogContext() -> MemoryLog.Context {
        var spawners = 0, affordable = 0, occupied = 0
        for cell in flatBoard where cell.isUnlocked {
            if !cell.isEmpty { occupied += 1 }
            if let species = cell.producer?.species {
                spawners += 1
                if canAffordSpawnerTap(species: species) { affordable += 1 }
            }
        }
        return MemoryLog.Context(spawnersOnBoard: spawners,
                                 spawnersAffordable: affordable,
                                 occupiedCells: occupied)
    }
    #endif

    // MARK: Merge hint (idle nudge)
    //
    // After a few seconds of no board interaction, nudge one mergeable pair
    // toward each other and back, repeating until the player acts. Lives in
    // its own small pair of properties rather than touching `board` — the
    // per-second `tickProducers()` bug fixed elsewhere in this file was
    // exactly this mistake (a passive, repeating visual update mutating the
    // one array every board-reading view depends on, forcing a full 63-cell
    // re-render every time it fired). `mergeHintPair`/`mergeHintPulsedIn`
    // are read only by the two cells actually being hinted.

    /// The two board positions currently nudging toward each other, or `nil`
    /// if no hint is showing. Read by `MergeBoardView.boardGridView` to offset
    /// just those two cells.
    var mergeHintPair: (GridPosition, GridPosition)? = nil
    /// `true` while the hinted pair is nudged toward each other; `false` at
    /// rest. MergeBoardView animates the transition between the two.
    var mergeHintPulsedIn: Bool = false

    @ObservationIgnored private var lastBoardInteractionAt = Date()
    @ObservationIgnored private var mergeHintPhaseChangedAt = Date()

    private let mergeHintIdleDelay: Double = 4
    /// Matches `timerTick()`'s own ~1s cadence exactly. A value even slightly
    /// above 1.0 (e.g. 1.1) aliases against a 1Hz timer whose real fire gaps
    /// are ~1.00-1.05s: the `>=` check fails on the very next tick and only
    /// passes on the one after, halving the intended pulse rate. At 1.0 every
    /// eligible tick clears the threshold, so the phase toggles cleanly once
    /// per second.
    private let mergeHintPulseInterval: Double = 1.0

    /// Call from any player-initiated board interaction (tap, drag) to reset
    /// the idle clock and dismiss any hint currently showing.
    func noteBoardInteraction() {
        lastBoardInteractionAt = Date()
        guard mergeHintPair != nil else { return }
        mergeHintPair = nil
        mergeHintPulsedIn = false
    }

    /// Advances the idle-hint state machine. Called once a second from
    /// `timerTick()` — cheap (a couple of `Date` comparisons; the O(rows×cols)
    /// pair search only runs once per idle period, not every tick).
    private func updateMergeHint() {
        let now = Date()
        guard now.timeIntervalSince(lastBoardInteractionAt) >= mergeHintIdleDelay else { return }
        guard now.timeIntervalSince(mergeHintPhaseChangedAt) >= mergeHintPulseInterval else { return }
        mergeHintPhaseChangedAt = now
        if mergeHintPair == nil {
            guard let pair = findMergeableHintPair() else { return }
            mergeHintPair = pair
        }
        mergeHintPulsedIn.toggle()
    }

    /// First mergeable pair found scanning the board in row-major order —
    /// deterministic and cheap, not chosen by any particular relevance metric.
    /// Excludes pairs already at their chain's top tier (merging two of those
    /// is a no-op). An *active* bubbled animal counts as a partner for a normal
    /// one of the same species and level (specs/Spec_MergeFreesBubble.md);
    /// two bubbled animals never pair (a bubbled piece can't be dragged), and a
    /// decayed bubble is skipped (it's waiting to be collected for coins).
    /// The pair is ordered (piece to drag, piece to drop onto), so with a bubble
    /// the normal animal always comes first — the hint nudges the first toward
    /// the second.
    func findMergeableHintPair() -> (GridPosition, GridPosition)? {
        var firstNormal: [String: GridPosition] = [:]
        var firstBubble: [String: GridPosition] = [:]
        for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPosition(row: r, col: c)
                guard boardState.isUnlocked(at: pos),
                      let item = boardState.item(at: pos),
                      !item.isBubbleDecayed(),
                      ContentRegistry.shared.nextTier(item.chainID, after: item.tier) != nil else { continue }
                let key = "\(item.chainID)|\(item.tier)"
                if item.bubbledAt == nil {
                    if let firstPos = firstNormal[key] { return (firstPos, pos) }
                    if let bubblePos = firstBubble[key] { return (pos, bubblePos) }
                    firstNormal[key] = pos
                } else {
                    if let normalPos = firstNormal[key] { return (normalPos, pos) }
                    if firstBubble[key] == nil { firstBubble[key] = pos }
                }
            }
        }
        return nil
    }

    // MARK: Persistence

    private func captureState() -> GameState {
        var s = GameState(
            board: board,
            kibble: 0, dogTags: 0, score: score,
            rescueCount: rescueCount,
            ambassadors: ambassadors, mergeCount: mergeCount,
            secondsUntilNextKibble: 0,
            playerLevel: 0, playerXP: 0, unlockedChainIDs: [],
            inventory: [], inventoryRow1Unlocked: false, inventoryRow2Unlocked: false,
            activeQuests: [], dailyChallenges: [], dailyChallengeStreak: 0,
            dailyChallengeBonusClaimed: false, adoptionOrders: [],
            spotlightMergesThisWeek: 0,
            materialCounts: InventoryStore.emptyMaterialCounts(), producerStorage: [:], overflowProducerStorage: [],
            completedAreaIDs: completedAreaIDs, areaUpgradeLevels: areaUpgradeLevels,
            spawnMultiplier: 0,
            cardInventory: cardInventory, starCount: starCount,
            completedAlbumIDs: completedAlbumIDs, pendingCardPacks: pendingCardPacks,
            jokerCards: jokerCards, rareJokerCards: rareJokerCards,
            pendingOutgoingTrades: pendingOutgoingTrades,
            pendingIncomingTrades: pendingIncomingTrades,
            cardsSentToday: cardsSentToday, lastCardSendDate: lastCardSendDate,
            coins: coins, coinsEarnedThisWeek: coinsEarnedThisWeek,
            weeklyGoalBronzeClaimed: weeklyGoalBronzeClaimed,
            weeklyGoalSilverClaimed: weeklyGoalSilverClaimed,
            weeklyGoalGoldClaimed: weeklyGoalGoldClaimed,
            lastWeeklyGoalReset: lastWeeklyGoalReset,
            weeklyGoldCompletions: weeklyGoldCompletions,
            monthlyGoalClaimed: monthlyGoalClaimed,
            lastMonthlyGoalReset: lastMonthlyGoalReset,
            carePointsThisWeek: carePointsThisWeek,
            claimedCarePointTiers: claimedCarePointTiers,
            smilePointsBanked: smilePointsBanked,
            lastLoginDate: nil, loginStreak: 0, loginDayIndex: 0,
            lastDailyChallengeReset: nil, lastSpotlightWeek: 0,
            adsWatchedToday: 0, lastAdWatchDate: nil,
            purchasedBoardRows: 0,
            passLastClaimDate: passLastClaimDate,
            loyaltyClubDayIndex: loyaltyClubDayIndex,
            loyaltyClubLastClaimDate: loyaltyClubLastClaimDate,
            loyaltyClubStreak: loyaltyClubStreak,
            eventProgress: eventProgress,
            inviteProgress: inviteProgress,
            ambassadorQuestProgress: ambassadorQuestProgress,
            pendingMaterialLots: pendingMaterialLots,
            lastActiveDate: Date()
        )
        s.pityStates = pityStates
        s.unlockedSuperpowerSpecies = unlockedSuperpowerSpecies
        s.superpowerCooldownEnds    = superpowerCooldownEnds
        s.boardTheme                = boardTheme
        s.boardThemePrompted        = boardThemePrompted
        s.trophyCounts              = trophyCounts
        s.claimedCollectionPrizeIDs = claimedCollectionPrizeIDs
        s.seenTutorialMoments       = seenTutorialMoments
        s.lagomorphMergeCount       = lagomorphMergeCount
        s.lastMergeTimestamp        = lastMergeTimestamp
        s.lastMergedSpeciesRaw      = lastMergedSpeciesRaw
        s.equineSprintRemaining     = equineSprintRemaining
        s.pouchItems                = pouchItems
        s.pouchExpiryTimestamp      = pouchExpiryTimestamp
        s.commerce                  = commerce
        s.playtestMetrics           = playtestMetrics
        s.passUnlockedEventIDs      = passUnlockedEventIDs
        s.claimedTradeIDs           = claimedTradeIDs
        s.piggyBankCoins            = piggyBankCoins
        s.freeChestReadyAt          = freeChestReadyAt
        s.parallelBoardState        = activeParallelBoardEvent?.makeSaveState() ?? heldParallelBoardState
        s.kibbleDrive               = kibbleDrive ?? heldKibbleDrive
        s.eventPins                 = eventPins
        kibbleEngine.capture(into: &s)
        inventoryStore.capture(into: &s)
        quests.capture(into: &s)
        adoptionBoardCoordinator.capture(into: &s)
        progression.capture(into: &s)
        dogTagStore.capture(into: &s)
        progressTrack.capture(into: &s)
        return s
    }

    private func apply(_ s: GameState) {
        board = s.board
        rows  = board.count
        let savedCols = board.first.map(\.count) ?? cols
        if savedCols < cols {
            for r in 0..<rows {
                let extras = (savedCols..<cols).map { c in freshBoardCell(row: r, col: c) }
                board[r].append(contentsOf: extras)
            }
        }
        // Migration: if saved board has fewer than 9 rows, pad to full size.
        if board.count < boardRows {
            for r in board.count..<boardRows {
                board.append((0..<cols).map { c in freshBoardCell(row: r, col: c) })
            }
        }
        rows = boardRows
        score = s.score
        rescueCount = s.rescueCount
        ambassadors = s.ambassadors; mergeCount = s.mergeCount
        ambassadorQuestProgress = s.ambassadorQuestProgress
        pendingMaterialLots     = s.pendingMaterialLots
        completedAreaIDs    = s.completedAreaIDs
        boardTheme          = s.boardTheme
        boardThemePrompted  = s.boardThemePrompted
        trophyCounts        = s.trophyCounts
        areaUpgradeLevels   = s.areaUpgradeLevels
        cardInventory       = s.cardInventory
        starCount           = s.starCount
        completedAlbumIDs   = s.completedAlbumIDs
        claimedCollectionPrizeIDs = s.claimedCollectionPrizeIDs
        seenTutorialMoments = s.seenTutorialMoments
        pendingCardPacks    = s.pendingCardPacks
        jokerCards          = s.jokerCards
        rareJokerCards      = s.rareJokerCards
        pendingOutgoingTrades = s.pendingOutgoingTrades
        pendingIncomingTrades = s.pendingIncomingTrades
        cardsSentToday      = s.cardsSentToday
        lastCardSendDate    = s.lastCardSendDate
        passLastClaimDate        = s.passLastClaimDate
        loyaltyClubDayIndex      = s.loyaltyClubDayIndex
        loyaltyClubLastClaimDate = s.loyaltyClubLastClaimDate
        loyaltyClubStreak        = s.loyaltyClubStreak
        eventProgress            = s.eventProgress
        inviteProgress           = s.inviteProgress
        coins                    = s.coins
        coinsEarnedThisWeek      = s.coinsEarnedThisWeek
        weeklyGoalBronzeClaimed  = s.weeklyGoalBronzeClaimed
        weeklyGoalSilverClaimed  = s.weeklyGoalSilverClaimed
        weeklyGoalGoldClaimed    = s.weeklyGoalGoldClaimed
        lastWeeklyGoalReset      = s.lastWeeklyGoalReset
        weeklyGoldCompletions    = s.weeklyGoldCompletions
        monthlyGoalClaimed       = s.monthlyGoalClaimed
        lastMonthlyGoalReset     = s.lastMonthlyGoalReset
        carePointsThisWeek       = s.carePointsThisWeek
        claimedCarePointTiers    = s.claimedCarePointTiers
        smilePointsBanked        = s.smilePointsBanked
        pityStates                = s.pityStates
        unlockedSuperpowerSpecies = s.unlockedSuperpowerSpecies
        superpowerCooldownEnds    = s.superpowerCooldownEnds
        lagomorphMergeCount       = s.lagomorphMergeCount
        lastMergeTimestamp        = s.lastMergeTimestamp
        lastMergedSpeciesRaw      = s.lastMergedSpeciesRaw
        equineSprintRemaining     = s.equineSprintRemaining
        pouchItems                = s.pouchItems
        pouchExpiryTimestamp      = s.pouchExpiryTimestamp
        commerce                  = s.commerce
        playtestMetrics           = s.playtestMetrics
        passUnlockedEventIDs      = s.passUnlockedEventIDs
        claimedTradeIDs           = s.claimedTradeIDs
        piggyBankCoins            = s.piggyBankCoins
        freeChestReadyAt          = s.freeChestReadyAt
        heldParallelBoardState      = s.parallelBoardState
        kibbleDrive                 = s.kibbleDrive
        heldKibbleDrive             = nil
        eventPins                   = s.eventPins
        kibbleEngine.restore(from: s)
        inventoryStore.restore(from: s)
        quests.restore(from: s)
        adoptionBoardCoordinator.restore(from: s)
        progression.restore(from: s)
        dogTagStore.restore(from: s)
        progressTrack.restore(from: s)
        kibbleEngine.rollOverExchangeDayIfNeeded()

        recalcBoardIsFull()
        recalcActiveBonuses()
        ensureStartingProducer()
    }

    /// Monotonic tie-breaker for GameStore's write-ordering guard — see
    /// `GameStore.lastWrittenSequence`'s doc comment for why this replaced
    /// an earlier `Date()`-based design.
    private var saveSequence = 0

    private func nextSaveSequence() -> Int {
        saveSequence += 1
        return saveSequence
    }

    private func save() { GameStore.save(captureState(), sequence: nextSaveSequence()) }
    func persist() { GameStore.saveAndSync(captureState(), sequence: nextSaveSequence()) }
    /// Synchronous counterpart to `persist()`, for app-suspension moments.
    func persistNow() { GameStore.saveNow(captureState(), sequence: nextSaveSequence()) }

    // MARK: Background/foreground catch-up
    //
    // `startTimer()`'s live Timer only advances regen while the app is in the
    // foreground — iOS suspends it (no CPU) once backgrounded, so time spent in
    // another app is otherwise lost rather than credited on return. `init()`
    // already catches up correctly on a cold launch via `applyOfflineProgress`,
    // but that only runs once per process; these two hooks extend the same
    // catch-up to a plain background→foreground cycle within one process.

    private var backgroundedAt: Date? = nil

    /// Records when the app left the foreground. Guarded so the transient
    /// `.inactive` scenePhase fired on the way *back* to `.active` (the
    /// background → inactive → active sequence) doesn't clobber the original
    /// timestamp with "now".
    func appDidEnterBackground() {
        if backgroundedAt == nil { backgroundedAt = Date() }
    }

    /// Applies regen/cooldown progress for the time spent backgrounded, then
    /// clears the marker so the next background cycle starts fresh.
    func appDidBecomeActive() {
        guard let backgroundedAt else { return }
        self.backgroundedAt = nil
        applyOfflineProgress(since: backgroundedAt)
    }

    private func applyOfflineProgress(since lastActive: Date) {
        let elapsed = Date().timeIntervalSince(lastActive)
        guard elapsed >= 1 else { return }
        let secs = Int(elapsed)

        kibbleEngine.applyOfflineProgress(secs: secs, bonusPerRegen: cachedActiveBonuses.kibblePerRegen)

        // Sprint (Equines .pony): a plain per-tick countdown, foreground-only —
        // without this it pauses instead of expiring on wall-clock time, letting the
        // "double kibble regen for 60s" buff be stretched indefinitely by backgrounding.
        if equineSprintRemaining > 0 {
            equineSprintRemaining = max(0, equineSprintRemaining - elapsed)
        }

        // Producer cooldowns need no offline catch-up: readyAt is a wall-clock
        // timestamp (see ProducerTile.readyAt's doc comment), so isReady/
        // cooldownRemaining are already correct the moment this reads them.

        adoptionBoardCoordinator.applyOfflineProgress(
            elapsed: elapsed,
            unlockedChainIDs: progression.unlockedAnimalChainIDs,
            playerLevel: progression.playerLevel
        )
    }

    #if DEBUG
    /// Places one full Kibble Crate on a random empty cell (cards and chests stage 3).
    /// Nothing sells a crate yet, so this is the only way to get one for testing.
    func debugGrantKibbleCrate() {
        guard let target = emptyUnlockedCells.randomElement() else { triggerToast(.boardFull); return }
        boardState.setProducer(ProducerTile(level: .kibbleCrate), at: target.position)
        recalcBoardIsFull()
        persist()
    }

    func resetToFreshGame() {
        GameStore.clear()
        score = 0; rescueCount = 0; ambassadors = 0; mergeCount = 0; ambassadorQuestProgress = 0; pendingMaterialLots = []
        kibbleEngine.kibble = startingKibble
        kibbleEngine.dogTags = 0
        kibbleEngine.secondsUntilNextKibble = kibbleRegenSecs
        kibbleEngine.adsWatchedToday = 0; kibbleEngine.lastAdWatchDate = nil
        progression.playerLevel = 1; progression.playerXP = 0
        progression.unlockedChainIDs = startingChainIDs
        progression.unlockedProducerShopTiers = []   // family spawners earned via map, not shop
        rows = boardRows
        inventoryStore.inventory = Array(repeating: nil, count: totalInventorySlots)
        inventoryStore.inventoryRow1Unlocked = false
        inventoryStore.inventoryRow2Unlocked = false
        inventoryStore.materialCounts = InventoryStore.emptyMaterialCounts()
        inventoryStore.producerStorage = [:]
        inventoryStore.overflowProducerStorage = Array(repeating: nil, count: totalProducerOverflowSlots)
        completedAreaIDs = []; areaUpgradeLevels = [:]
        boardTheme = .meadow; boardThemePrompted = false
        trophyCounts = [:]
        seenTutorialMoments = []
        pendingFrictionTip = nil
        coins = 0; coinsEarnedThisWeek = 0; piggyBankCoins = 0; freeChestReadyAt = .distantPast
        weeklyGoalBronzeClaimed = false; weeklyGoalSilverClaimed = false; weeklyGoalGoldClaimed = false
        lastWeeklyGoalReset = nil; weeklyGoldCompletions = 0
        monthlyGoalClaimed = false; lastMonthlyGoalReset = nil
        carePointsThisWeek = 0; claimedCarePointTiers = []; smilePointsBanked = 0; pendingMilestone = nil
        kibbleDrive = nil
        heldKibbleDrive = nil
        eventPins = [:]
        cachedActiveBonuses = UpgradeBonus()
        selectedCell = nil; draggingFrom = nil
        quests.dailyChallengeStreak = 0; quests.dailyChallengeBonusClaimed = false
        quests.spotlightMergesThisWeek = 0
        quests.lastLoginDate = nil; quests.loginStreak = 0; quests.loginDayIndex = 0; quests.loginTotalDays = 0
        quests.lastDailyChallengeReset = nil; quests.lastSpotlightWeek = 0
        passLastClaimDate = nil
        loyaltyClubDayIndex = 0; loyaltyClubLastClaimDate = nil; loyaltyClubStreak = 0
        eventProgress = EventProgress(); inviteProgress = InviteProgress()
        progressTrack.reset()
        // Found reviewing Parallel Board (18 Aug 2026): every other piece of
        // live-ops state above gets wiped, but activeParallelBoardEvent
        // didn't — a debug reset while a parallel-board event happened to be
        // active left the old coordinator's board/energy in memory, and the
        // save() at the end of this function would then persist that stale
        // state into the otherwise-fresh save. Discarding it here matches
        // this function's own "every other subsystem" precedent; a fresh
        // coordinator is recreated the same launch-only way every other
        // event type already is, next time checkEventLifecycle() runs.
        activeParallelBoardEvent = nil
        heldParallelBoardState = nil
        unlockedSuperpowerSpecies = []; superpowerCooldownEnds = [:]
        lagomorphMergeCount = 0; lastMergeTimestamp = 0; lastMergedSpeciesRaw = nil
        equineSprintRemaining = 0; pouchItems = [nil, nil]; pouchExpiryTimestamp = 0
        preMoveSnapshot = nil; leapMode = false; leapSourceCell = nil
        showSuperpowerUnlockBanner = false; superpowerUnlockBannerSpecies = nil; showPouchPanel = false
        inventoryStore.showInventory = false
        showLoginReward = false
        progression.showLevelUpBanner = false
        showAmbassadorBanner = false

        freshStart()
        checkDailyLogin()
        checkDailyChallengeReset()
        updateWeeklySpotlight()
        save()
    }

    /// Debug-only shortcut to reach `isMonetizationUnlocked` without real
    /// play. Added because `Spec_Phase6b_RewardLadder.md` §5 found no faster
    /// path existed — `resetToFreshGame()` above resets *away* from this
    /// state, not toward it — while trying to verify the Reward Ladder on
    /// screen. Bumps rather than sets `playerLevel`, so real progress is
    /// never lowered by calling this.
    func unlockMonetizationForTesting() {
        commerce.hasReachedFirstWall = true
        progression.playerLevel = max(progression.playerLevel, monetizationUnlockLevel)
        save()
    }

    /// Drives the real `applyKibbleDrivePurchase` without StoreKit, so the
    /// catch-up grant (§7 open question 5) can be watched on screen.
    /// `simctl launch` attaches no StoreKit configuration, so a genuine
    /// purchase cannot be made from a command-line-installed build — the same
    /// gap `TODO.md` records for Reward Ladder rung 1, which still needs a real
    /// Xcode Run to close. This exercises the grant and the purchase flip; it
    /// does **not** exercise StoreKit, `grantIfNew`, or the transaction
    /// listener, and is not a substitute for that outstanding check.
    func simulateKibbleDrivePurchaseForTesting() {
        applyKibbleDrivePurchase()
        save()
    }
    #endif

    // MARK: Cached state helpers

    private func recalcBoardIsFull() {
        boardState.recalc()
        recalcExchangeableTrios()
    }

    // MARK: Spawning

    // MARK: Producer tiles

    /// A spawned item in flight from its producer to the cell it landed in
    /// (specs/Spec_SpawnFlight.md). The item is already in board state; the view
    /// hides it in `to` and draws the arc until `spawnFlightDuration` passes.
    struct SpawnFlight: Identifiable, Equatable {
        let id = UUID()
        let from: GridPosition
        let to: GridPosition
        let item: BoardItem
    }

    /// Flights currently in the air. A list, not one slot: a boosted tap can
    /// land a free bonus spawn right behind the main one.
    var spawnFlights: [SpawnFlight] = []

    /// Merge phases 1–2 (Spec_BoardAnimation_Draft.md §8): the two source items,
    /// already gone from board state, still drawn sliding together and imploding
    /// in `to` until `mergeImplosionDuration` passes. Session-only, never persisted.
    struct MergeImplosion: Identifiable, Equatable {
        let id = UUID()
        let from: GridPosition      // where the dragged source came from
        let to: GridPosition        // where both converge and the result lands
        let sourceItem: BoardItem   // the dragged item (may be a wildcard)
        let targetItem: BoardItem   // the item it was dropped on
    }

    /// Implosions currently playing. A list, not one slot, for the same reason
    /// as `spawnFlights`: two quick merges in different cells overlap.
    var mergeImplosions: [MergeImplosion] = []

    /// Places a freshly-resolved spawn item on the board and applies the bookkeeping shared
    /// by every rescue-producer path in `activateProducer` (currency spend, notification
    /// reschedule, XP/quest updates, spawn-in animation). Extracted because the
    /// family-spawner and legacy rescue-tier branches previously duplicated this verbatim.
    /// `from` is the producer that spawned the item; nil (or the same cell)
    /// places it with no flight.
    private func finishSpawn(item: BoardItem, at target: BoardCell, cost: Int, from: GridPosition? = nil) {
        boardState.setItem(item, at: target.position)
        kibbleEngine.kibble -= cost
        updateAllAfterSpend(kind: .kibble, amount: cost)
        rescheduleKibbleFullNotification()
        rescueCount += 1
        recalcBoardIsFull()
        grantXP(xpPerRescue)
        updateAllAfterRescue()
        if let from, from != target.position {
            // The landing pop and sparkle wait for the arc to arrive.
            let flight = SpawnFlight(from: from, to: target.position, item: item)
            spawnFlights.append(flight)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(spawnFlightDuration))
                self.spawnFlights.removeAll { $0.id == flight.id }
                self.popCell(target.position)
            }
        } else {
            popCell(target.position)
        }
    }

    /// The scale-and-sparkle pop on a cell, cleared after 600 ms.
    private func popCell(_ pos: GridPosition) {
        animatingCell = pos
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            self.animatingCell = nil
        }
    }

    /// Phase 4, Task 4.3: rolls for a bonus extra spawn on a boosted tap —
    /// always an animal of the species just tapped, regardless of what that
    /// tap's own drop resolved to. Silently does nothing at ×1 or when the
    /// board has no room; a bonus should never itself trigger a "Board Full"
    /// complaint. Free (cost: 0) and routed through `finishSpawn` so it still
    /// counts as a rescue and grants XP.
    ///
    /// `bonusRoll` and `legendaryRoll` exist only so a test can force the two
    /// dice (the defaults are the production rolls, unchanged); the landing
    /// cell is still chosen at random among the empty unlocked cells.
    func maybeGrantBonusSpawn(species: AnimalSpecies, chainID: ChainID, spawnTier: Int, from: GridPosition? = nil,
                              bonusRoll: Double = Double.random(in: 0..<1),
                              legendaryRoll: Double = Double.random(in: 0..<1)) {
        let chance = bonusSpawnChance(forMultiplierTier: spawnTierIndex(forMultiplier: progression.spawnMultiplier))
        guard chance > 0, bonusRoll < chance,
              let target = emptyUnlockedCells.randomElement() else { return }
        let maxTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? spawnTier
        let isLegendary = legendaryRoll < legendaryBonusShare
        let bonusTier = isLegendary ? min(spawnTier + 1, maxTier) : spawnTier
        let label = ContentRegistry.shared.tier(chainID, bonusTier)?.name ?? species.name
        enqueueToast(Toast(kind: .info(isLegendary ? "✨ Legendary! +1 \(label)" : "🍀 Lucky! +1 \(label)")))
        finishSpawn(item: BoardItem(chainID: chainID, tier: bonusTier), at: target, cost: 0, from: from)
    }

    /// Task 1.4 (Phase 1) — records a kibble-wall event (hit zero kibble while
    /// trying to act). `hasReachedFirstWall` gates `isMonetizationUnlocked`
    /// (Phase 3, Task 3.4) together with player level.
    /// One board snapshot for `PlaytestMetrics`, capped at one a day by the
    /// metrics struct itself.
    ///
    /// Taken at load rather than at a gameplay moment on purpose: sampling on
    /// claim or merge would catch the board at its most stocked and report an
    /// occupancy the player never actually sits at. Load is the closest thing
    /// to an arbitrary moment the game has.
    func recordBoardSample() {
        var spawnersOnBoard = 0
        var occupied = 0
        var unlocked = 0
        for cell in flatBoard where cell.isUnlocked {
            unlocked += 1
            if !cell.isEmpty { occupied += 1 }
            if cell.producer?.level == .familySpawner { spawnersOnBoard += 1 }
        }
        playtestMetrics.recordBoardSample(
            spawnersOnBoard: spawnersOnBoard,
            spawnersStashed: inventoryStore.familySpawnerStorage.count,
            occupiedCells: occupied,
            unlockedCells: unlocked)
    }

    private func recordWallEvent(chainID: String?, tier: Int?) {
        commerce.wallEventsTotal += 1
        commerce.lastWallDate = Date()
        commerce.lastWallChainID = chainID
        commerce.lastWallTier = tier
        commerce.hasReachedFirstWall = true
    }

    func activateProducer(at pos: GridPosition) {
        guard var producer = boardState.producer(at: pos) else { return }

        if producer.level == .familySpawner, let species = producer.species {
            // Cooling down (specs/Spec_SpawnerCooldown.md): a tap offers the skip
            // instead of spawning. Checked first so the wait is never bypassed.
            guard producer.isReady else {
                requestSpawnerSkip(at: pos)
                noteRestingSpawnerTap(at: pos)
                selectedCell = pos
                return
            }
            // Family spawner — kibble-based, unlimited, species-specific animal chain
            let chainID = ContentRegistry.animalChainID(species)
            let maxTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? 0
            // The multiplier picks the tier (×1/2/4/8 → level 1/2/3/4) and the
            // price is the multiplier itself in kibble.
            var spawnTier = min(spawnTierIndex(forMultiplier: progression.spawnMultiplier), maxTier)
            // Bask (Reptiles .turtle): half kibble cost — folded into spawnerTapCost
            // so this and the affordance shimmer's gate can never disagree.
            let cost = spawnerTapCost(species: species)
            guard kibbleEngine.kibble >= cost else {
                recordWallEvent(chainID: chainID, tier: spawnTier)
                triggerToast(.noKibble); selectedCell = pos; return
            }
            let empty = emptyUnlockedCells
            guard let target = empty.randomElement() else {
                triggerToast(.boardFull); selectedCell = pos; return
            }
            closeNoMergesTipOnSpawn()

            // High-Tier Drop guarantee: force tier ≥ 2 and consume the buff.
            if producer.nextDropGuaranteedHighTier {
                spawnTier = min(2, maxTier)
                producer.nextDropGuaranteedHighTier = false
                boardState.setProducer(producer, at: pos)
            }
            // Hibernate Bonus (Ursids .owl): after 5 idle minutes, force Stage 3 (tier 2).
            let hibernateActive = unlockedSuperpowerSpecies.contains(AnimalSpecies.owl.rawValue)
            if hibernateActive && lastMergeTimestamp > 0
                && Date().timeIntervalSince1970 - lastMergeTimestamp >= 300 {
                spawnTier = min(2, maxTier)
                lastMergeTimestamp = Date().timeIntervalSince1970  // reset idle clock
            }

            var pityState = pityStates[species.rawValue] ?? PityState()
            let dropResult = SubObjectSystem.resolveSpawnerDrop(
                species: species,
                pityState: &pityState,
                spawnTier: spawnTier,
                dropRateBonus: cachedActiveBonuses.subObjectDropRateBonus
            )
            pityStates[species.rawValue] = pityState
            let spawnedItem: BoardItem
            switch dropResult {
            case .animal(let tier):
                spawnedItem = BoardItem(chainID: chainID, tier: tier)
            case .subObject(let subChainID):
                // Hoard (Rodents .hamster): sub-objects spawn at tier 1 (Stage 2) instead of tier 0.
                let hoardActive = species == .hamster && unlockedSuperpowerSpecies.contains(AnimalSpecies.hamster.rawValue)
                let subTier = hoardActive ? min(1, ContentRegistry.shared.chain(subChainID)?.maxTier ?? 0) : 0
                spawnedItem = BoardItem(chainID: subChainID, tier: subTier)
            case .currency(let currencyChainID, let tier):
                spawnedItem = BoardItem(chainID: currencyChainID, tier: tier)
            }
            // Scout (Avians .bird): after spawning, pre-roll next drop and cache it.
            if unlockedSuperpowerSpecies.contains(AnimalSpecies.bird.rawValue) {
                var pityForPreview = pityStates[species.rawValue] ?? PityState()
                let preview = SubObjectSystem.resolveSpawnerDrop(
                    species: species,
                    pityState: &pityForPreview,
                    spawnTier: spawnTier,
                    dropRateBonus: cachedActiveBonuses.subObjectDropRateBonus
                )
                if var p = boardState.producer(at: pos) {
                    if case .subObject = preview { p.scoutPreviewIsSubObject = true }
                    else { p.scoutPreviewIsSubObject = false }
                    boardState.setProducer(p, at: pos)
                }
            }
            finishSpawn(item: spawnedItem, at: target, cost: cost, from: pos)
            closeCoachMark(.firstSpawn)   // the player's first real spawn tap
            maybeGrantBonusSpawn(species: species, chainID: chainID, spawnTier: spawnTier, from: pos)
            // Re-read the tile: the Scout preview above rewrote it, and a stale
            // local copy would overwrite that. The bonus spawn is free, so only
            // this tap's `cost` counts toward the cooldown.
            if var tile = boardState.producer(at: pos) {
                let startedCooldown = tile.recordKibbleSpent(cost)
                boardState.setProducer(tile, at: pos)
                if startedCooldown { scheduleSpawnerCooldownRefresh(at: pos, readyAt: tile.readyAt) }
            }
        } else if producer.level.targetCategory == .animal {
            // Legacy rescue-tier producers (rescueCrate/shelterPod/fosterHome) — random family
            // Priced at the multiplier, same as the family spawner.
            // Unlike the family spawner branch above, these are NOT unlimited — they carry
            // a real per-level cooldown/chargesRemaining (30-60s, 5-12 charges) that this
            // branch used to skip entirely, making any legacy tile an unlimited free spawner.
            guard producer.isReady else { selectedCell = pos; return }
            let cost = currentSpawnCost
            guard kibbleEngine.kibble >= cost else {
                // Which chain would be picked is randomized below and never reached —
                // nothing specific was actually blocked, so record no chain/tier.
                recordWallEvent(chainID: nil, tier: nil)
                triggerToast(.noKibble); selectedCell = pos; return
            }
            let empty = emptyUnlockedCells
            guard let target = empty.randomElement() else {
                triggerToast(.boardFull); selectedCell = pos; return
            }
            let chainID = ContentRegistry.randomChainID(in: .animal, from: progression.unlockedChainIDs)
                ?? progression.unlockedAnimalChainIDs.first
                ?? ContentRegistry.animalChainID(.dog)
            let maxTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? 0
            let spawnTier = min(spawnTierIndex(forMultiplier: progression.spawnMultiplier), maxTier)
            finishSpawn(item: BoardItem(chainID: chainID, tier: spawnTier), at: target, cost: cost)
            closeCoachMark(.firstSpawn)
            producer.startCooldown()
            producer.chargesRemaining -= 1
            boardState.setProducer(producer.chargesRemaining > 0 ? producer : nil, at: pos)
        } else {
            if producer.isReady {
                let empty = emptyUnlockedCells.filter { $0.position != pos }
                if let target = empty.randomElement() {
                    let chainID = producer.level.targetChainID ?? ContentRegistry.animalChainID(.dog)
                    boardState.setItem(BoardItem(chainID: chainID, tier: producer.emitTier), at: target.position)
                    producer.startCooldown()
                    producer.chargesRemaining -= 1
                    boardState.setProducer(producer.chargesRemaining > 0 ? producer : nil, at: pos)
                    recalcBoardIsFull()
                    animatingCell = target.position
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(600))
                        self.animatingCell = nil
                    }
                } else {
                    triggerToast(.boardFull)
                }
            }
        }
        selectedCell = pos
    }

    // MARK: Producer shop

    func buyProducer(_ level: ProducerLevel) {
        guard kibbleEngine.dogTags >= level.dogTagCost else { return }
        let empty = emptyUnlockedCells
        guard let target = empty.randomElement() else { triggerToast(.boardFull); return }
        kibbleEngine.dogTags -= level.dogTagCost
        updateAllAfterSpend(kind: .dogTags, amount: level.dogTagCost)
        boardState.setProducer(ProducerTile(level: level), at: target.position)
        recalcBoardIsFull()
        persist()
    }

    // MARK: Dog Tag store (Task 2.3c)

    /// Refreshes the day's stock. Safe to call whenever the store is shown.
    func refreshDogTagStore() {
        dogTagStore.rotateIfNeeded(deepestUnlockedTier: deepestUnlockedTier,
                                   unlockedChainIDs: progression.unlockedChainIDs)
    }

    /// Paid reroll (Task 3.2): spends `dogTagStoreRefreshCost` to reroll the
    /// day's stock immediately, bypassing the daily-rotation cache. Returns
    /// false if the player can't afford it.
    @discardableResult
    func paidRefreshDogTagStore() -> Bool {
        guard kibbleEngine.dogTags >= dogTagStoreRefreshCost else { return false }
        kibbleEngine.dogTags -= dogTagStoreRefreshCost
        updateAllAfterSpend(kind: .dogTags, amount: dogTagStoreRefreshCost)
        dogTagStore.forceRefresh(deepestUnlockedTier: deepestUnlockedTier,
                                 unlockedChainIDs: progression.unlockedChainIDs)
        SoundManager.shared.playButtonTap()
        HapticManager.shared.lightTap()
        persist()
        return true
    }

    /// Buys one stock-limited board item. Returns false if it's already sold,
    /// unaffordable, or there's nowhere to put it.
    @discardableResult
    func purchaseDogTagStoreSlot(_ slot: DogTagStoreSlot) -> Bool {
        guard !slot.purchased,
              kibbleEngine.dogTags >= slot.priceDogTags else { return false }
        let maxTier = ContentRegistry.shared.chain(slot.chainID)?.maxTier ?? 0
        let item = BoardItem(chainID: slot.chainID, tier: min(slot.tier, maxTier))
        // Deduct only once the item has somewhere to land.
        guard placeOrBankItem(item) else { return false }
        kibbleEngine.dogTags -= slot.priceDogTags
        updateAllAfterSpend(kind: .dogTags, amount: slot.priceDogTags)
        dogTagStore.markPurchased(slotID: slot.id)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        persist()
        return true
    }

    /// The Item Store slot the chain viewer's "See in store" shortcut points at
    /// for this chain and tier (Spec_ChainViewerUpgrades_Draft.md §3.3 step 1).
    /// nil before the D7 gate, so the viewer shows nothing monetized. Otherwise
    /// the first unsold slot matching chain and tier; the store can stock the
    /// same chain and tier twice, and a sold slot is skipped rather than shown.
    func chainViewerStoreSlot(chainID: ChainID, tier: Int) -> DogTagStoreSlot? {
        guard isMonetizationUnlocked else { return nil }
        return dogTagStore.slots.first {
            !$0.purchased && $0.chainID == chainID && $0.tier == tier
        }
    }

    /// The slot with this id if it is still in stock and unsold, else nil.
    /// The shop re-resolves the viewer's focus id with this after its own stock
    /// refresh, so it never scrolls to a slot that was sold or replaced (§3.3
    /// step 2). Every rebuild makes new ids, so an old id matches nothing.
    func liveDogTagStoreSlot(id: UUID) -> DogTagStoreSlot? {
        dogTagStore.slots.first { $0.id == id && !$0.purchased }
    }

    // MARK: Wildcard (Gap_Analysis_Round2 3.5)

    /// Always available, unlike the daily-limited Item Store — a considered
    /// purchase the player reaches for whenever they're one item short, not a
    /// stock-limited offer. Returns false if unaffordable or there's nowhere
    /// to put it.
    @discardableResult
    func purchaseWildcard() -> Bool {
        guard kibbleEngine.dogTags >= wildcardCostDogTags else { return false }
        let item = BoardItem(chainID: ContentRegistry.wildcardChainID, tier: 0)
        guard placeOrBankItem(item) else { return false }
        kibbleEngine.dogTags -= wildcardCostDogTags
        updateAllAfterSpend(kind: .dogTags, amount: wildcardCostDogTags)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        persist()
        return true
    }

    /// Today's rung of the escalating Dog Tag ladder (Task 2.4).
    var currentTagExchange: DogTagKibbleExchange { kibbleEngine.currentTagExchange }

    /// Buys today's rung: kibble credited, or (cards and chests stage 4) a Kibble Crate
    /// placed through `placeOrStoreProducer`. Reports the Dog Tag spend to quests either way
    /// (owner Q12). A crate that has nowhere to go charges nothing and toasts `.boardFull`.
    @discardableResult
    func exchangeTagsForKibble() -> Bool {
        kibbleEngine.rollOverExchangeDayIfNeeded()
        let offer = currentTagExchange
        let spent: Int
        if offer.isCrate {
            guard kibbleEngine.dogTags >= offer.dogTagCost else { return false }
            guard let cost = kibbleEngine.exchangeTagsForCrate(
                deliver: { placeOrStoreProducer(ProducerTile(level: .kibbleCrate)) }
            ) else {
                triggerToast(.boardFull)
                return false
            }
            spent = cost
        } else {
            guard kibbleEngine.exchangeTagsForKibble() else { return false }
            spent = offer.dogTagCost
        }
        updateAllAfterSpend(kind: .dogTags, amount: spent)
        if offer.isCrate {
            SoundManager.shared.playQuestClaim()
            HapticManager.shared.successPattern()
        }
        persist()
        return true
    }

    /// Puts a producer on a random empty unlocked cell, else into producer storage (its own
    /// slot, else an overflow slot). False when there is nowhere to put it (owner Q10 a);
    /// the caller decides whether that refuses a Dog Tag purchase or credits kibble instead.
    func placeOrStoreProducer(_ tile: ProducerTile) -> Bool {
        if let target = emptyUnlockedCells.randomElement() {
            boardState.setProducer(tile, at: target.position)
            recalcBoardIsFull()
            return true
        }
        return inventoryStore.retireProducer(tile, playerLevel: progression.playerLevel)
    }

    /// How many producers of `level` could be kept right now without the
    /// 10-kibble fallback: free board cells, plus producer storage (that level's
    /// own slot if unlocked and empty, and the free overflow slots). Mirrors the
    /// order `placeProducerReward` tries them in.
    func producerRoom(for level: ProducerLevel) -> Int {
        let store = inventoryStore
        let designated = (progression.playerLevel >= level.storageUnlockLevel
                          && store.producerStorage[level.rawValue] == nil) ? 1 : 0
        let overflow = store.overflowProducerStorage.filter { $0 == nil }.count
        return emptyUnlockedCells.count + designated + overflow
    }

    /// True when a product grants no producers, or there is room to keep every one it
    /// grants: an energy pack's spawner(s) plus its Kibble Crate(s) (an XL pack grants 2 and
    /// 2). Room is free board cells, the free overflow slots, and each producer level's own
    /// storage slot once unlocked and empty. The shop shows "make room first"
    /// instead of the price when this is false, and `StoreManager.purchase`
    /// refuses before StoreKit is asked to charge (owner, 22 Nov 2026: a paid
    /// item is never downgraded). Level-up supply producers are free and keep
    /// the storage, then 10-kibble, fallback instead of blocking the level-up.
    func hasRoomForSpawners(of product: IAPProduct) -> Bool {
        guard let pack = product.energyPackContents else { return true }
        let need = pack.spawnerCount + pack.crates.count
        guard need > 0 else { return true }
        // `producerRoom` already counts the board, the overflow slots and the spawner level's
        // own slot; the crate's own slot is a separate place a crate can go.
        var room = producerRoom(for: pack.spawnerLevel)
        if !pack.crates.isEmpty,
           progression.playerLevel >= ProducerLevel.kibbleCrate.storageUnlockLevel,
           inventoryStore.producerStorage[ProducerLevel.kibbleCrate.rawValue] == nil {
            room += 1
        }
        return room >= need
    }

    /// Where a granted producer (an energy pack's spawner, a level-up supply
    /// producer) ended up.
    enum ProducerRewardPlacement: Equatable {
        case board
        /// The board was full, so it went to producer storage (the Producers
        /// tab), where it waits to be placed like any retired producer.
        case storage
        /// Board and producer storage were both full: the old 10-kibble
        /// fallback. See the owner decision in the PR before changing it.
        case kibbleFallback
    }

    /// Places a granted producer on a free board cell; on a full board, sends
    /// it to producer storage instead of converting it, so a paid spawner is
    /// never turned into a smaller reward while there is anywhere to keep it.
    /// Only when the board AND producer storage are full does the old 10-kibble
    /// fallback remain. The player is told whenever it does not land on the board.
    @discardableResult
    func placeProducerReward(_ level: ProducerLevel) -> ProducerRewardPlacement {
        placeProducerReward(ProducerTile(level: level), fallbackKibble: 10)
    }

    /// The same placement for a ready-made tile. `fallbackKibble` is what the player gets
    /// if the board and storage are both full: 10 for a spawner, the crate's whole raw
    /// value for a Kibble Crate (never less than the credit it replaced).
    @discardableResult
    func placeProducerReward(_ tile: ProducerTile, fallbackKibble: Int) -> ProducerRewardPlacement {
        let level = tile.level
        if let target = emptyUnlockedCells.randomElement() {
            boardState.setProducer(tile, at: target.position)
            recalcBoardIsFull()
            return .board
        }
        if inventoryStore.retireProducer(tile, playerLevel: progression.playerLevel) {
            enqueueToast(Toast(kind: .info("Board full: \(level.displayName) sent to Storage")))
            return .storage
        }
        kibbleEngine.kibble += fallbackKibble
        enqueueToast(Toast(kind: .info("No room for \(level.displayName): +\(fallbackKibble) Kibble instead")))
        return .kibbleFallback
    }

    @discardableResult
    private func spawnAnimal() -> Bool {
        let empty = emptyUnlockedCells
        guard let target = empty.randomElement() else { return false }
        let chainID = progression.unlockedAnimalChainIDs.randomElement()
                      ?? ContentRegistry.animalChainID(.dog)
        boardState.setItem(BoardItem(chainID: chainID, tier: 0), at: target.position)
        rescueCount += 1
        recalcBoardIsFull()
        updateAllAfterRescue()
        return true
    }

    // MARK: Board interaction

    func boardCellTapped(at pos: GridPosition) {
        noteBoardInteraction()
        HapticManager.shared.lightTap()

        // Leap mode: teleport-destination tap takes priority over everything else.
        if leapMode { handleLeapTap(at: pos); return }

        // Power-up apply: if a power-up is selected, try to apply it to a family spawner.
        if selectedPowerUpSlot != nil {
            if boardState.producer(at: pos)?.level == .familySpawner {
                applyPowerUpToSpawner(at: pos)
                return
            } else {
                // Tapped elsewhere — deselect power-up without applying.
                selectedPowerUpSlot = nil
            }
        }

        if boardState.item(at: pos)?.chainID == ContentRegistry.toolboxChainID {
            absorbToolbox(at: pos)
            return
        }
        if collectCurrencyItem(at: pos) {
            return
        }
        if collectCompletedSubObject(at: pos) { return }
        if collectDecayedBubbleIfAny(at: pos) {
            return
        }
        if boardState.hasProducer(at: pos) {
            activateProducer(at: pos)
            return
        }
        // Tapping never moves, swaps, or merges — it only selects, so the info
        // panel updates. Repositioning items on the board is drag-only (see the
        // DragGesture in MergeBoardView, which calls attemptMergeOrMove directly).
        if let sel = selectedCell, sel == pos {
            selectedCell = nil
        } else if boardState.item(at: pos) != nil, boardState.isUnlocked(at: pos) {
            inventoryStore.selectedInventorySlot = nil
            selectedCell = pos
            maybeShowSellVsOrderNudge(at: pos)
        } else {
            selectedCell = nil
        }
    }

    private static let sellVsOrderNudgeShownKey = "hasShownSellVsOrderNudge"
    private static let legacyTutorialCompletedKey = "tutorialCompleted"

    // MARK: Tutorial moments (Spec_ContextTutorial.md §6)

    func hasSeenTutorialMoment(_ moment: TutorialMoment) -> Bool {
        seenTutorialMoments.contains(moment.rawValue)
    }

    /// Records a moment as seen. Stored once; ids this build does not know are left in place.
    func markTutorialMomentSeen(_ moment: TutorialMoment) {
        guard !hasSeenTutorialMoment(moment) else { return }
        seenTutorialMoments.append(moment.rawValue)
    }

    // MARK: Coach marks (Spec_ContextTutorial.md §4.1, task 4.3 stage 2)

    /// When the last coach mark closed, for the gap before the next later-group
    /// tip. Session-only: the gap is about this sitting, so it is not saved.
    private var lastCoachMarkClosedAt: Date?

    /// The order lesson's session-only state (stage 3). `lastDeliveredOrderID` and
    /// `pendingAfterDeliverTip` carry "an order was just delivered" until the
    /// after-delivery tip closes; `splitOrderID` carries "a merge just took an
    /// animal an order was holding" until the split tip closes.
    private var lastDeliveredOrderID: UUID?
    private var pendingAfterDeliverTip = false
    private var splitOrderID: UUID?
    /// The card the on-hold tip (M3) was last shown on.
    private var shownOnHoldOrderID: UUID?

    /// The friction lesson's session-only state (stage 4). A friction event (the
    /// board-full toast, a first store, a tap on a resting spawner) sets
    /// `pendingFrictionTip` only if the gap since the last tip has run out, so a
    /// tip that could not show is dropped, never queued to appear stale later. It
    /// stays set until the tip closes, so the bubble does not vanish by itself.
    /// The out-of-kibble line (M11) and the no-merges tip (M12) need no latch: M11
    /// lives inside the kibble sheet and M12 is read off the board.
    private var pendingFrictionTip: TutorialMoment?
    private var restingSpawnerPosition: GridPosition?

    private func gapSinceLastTipHasRunOut(now: Date = Date()) -> Bool {
        guard let last = lastCoachMarkClosedAt else { return true }
        return now.timeIntervalSince(last) >= tutorialMomentGapSeconds
    }

    private func offerFrictionTip(_ moment: TutorialMoment, now: Date = Date()) {
        guard !hasSeenTutorialMoment(moment), pendingFrictionTip == nil,
              gapSinceLastTipHasRunOut(now: now) else { return }
        pendingFrictionTip = moment
    }

    /// "Board is Full" toast (M8).
    private func noteBoardFullToast() { offerFrictionTip(.boardFull) }

    /// A merge or a sell frees a cell, which is what the board-full tip asks for.
    private func closeBoardFullTipAfterAction() {
        if pendingFrictionTip == .boardFull { closeCoachMark(.boardFull) }
    }

    /// An animal went into storage (M8 done, M9). While the board-full tip is
    /// up the store finishes it and the stored tip follows at once: it is the
    /// same moment, the rule behind the basket, so the gap does not apply.
    private func noteItemStored() {
        if pendingFrictionTip == .boardFull {
            markTutorialMomentSeen(.boardFull)
            pendingFrictionTip = hasSeenTutorialMoment(.firstItemStored) ? nil : .firstItemStored
            return
        }
        offerFrictionTip(.firstItemStored)
    }

    /// A tap on a cooling family spawner (M10). Only before the D7 gate: after
    /// it the skip alert explains itself (M21) and the tip never shows.
    private func noteRestingSpawnerTap(at pos: GridPosition) {
        guard !isMonetizationUnlocked else { return }
        restingSpawnerPosition = pos
        offerFrictionTip(.spawnerResting)
    }

    /// The first family spawner that is ready and that the player can pay for.
    private var readyFamilySpawnerPosition: GridPosition? {
        for row in board {
            for cell in row {
                guard let tile = cell.producer, tile.level == .familySpawner, tile.isReady,
                      let species = tile.species else { continue }
                if kibbleEngine.kibble >= spawnerTapCost(species: species) { return cell.position }
            }
        }
        return nil
    }

    /// M12's trigger: nothing to merge, and a spawn is possible (ready, paid for, room for it).
    private var hasNoMergesLeftWithSpawnerReady: Bool {
        readyFamilySpawnerPosition != nil && !emptyUnlockedCells.isEmpty && findMergeableHintPair() == nil
    }

    /// A spawn tap is about to land. If the no-merges tip was up, this is the
    /// action it asks for. Checked before the new animal lands (it could make a
    /// pair), and only when the tip could have been showing, so a spawn inside
    /// the gap does not use the tip up unseen.
    private func closeNoMergesTipOnSpawn() {
        guard !hasSeenTutorialMoment(.noMergesLeft), gapSinceLastTipHasRunOut(),
              hasNoMergesLeftWithSpawnerReady else { return }
        closeCoachMark(.noMergesLeft)
    }

    /// The out-of-kibble line (M11) is offered inside the sheet until it has been
    /// seen once. It sits beside the nearest-order footer and never beside a
    /// refill row, even when the tap that opened the sheet also opened the D7
    /// gate (spec §5).
    var showsOutOfKibbleTip: Bool { !hasSeenTutorialMoment(.outOfKibble) }

    /// Orders a player can act on now: the persistent slots, and the urgent order
    /// while its clock runs. A delivered order holds nothing.
    private var openOrdersForTutorial: [AdoptionOrder] {
        var orders = adoptionBoardCoordinator.adoptionOrders.filter { !$0.isClaimed }
        if let urgent = adoptionBoardCoordinator.urgentOrder, isUrgentOrderDeliverable {
            orders.append(urgent)
        }
        return orders
    }

    /// An open order the board holds part of but not all.
    private func isPartHeld(_ order: AdoptionOrder, census: [ChainTierKey: Int]) -> Bool {
        let held = order.heldState(census: census)
        return !held.isReady && held.heldCopies.contains { $0 > 0 }
    }

    /// Where the family spawner is, for the first-spawn tip.
    private var familySpawnerPosition: GridPosition? {
        for row in board { for cell in row where cell.producer?.level == .familySpawner { return cell.position } }
        return nil
    }

    /// The snapshot the rule reads. Stage 2 fills in the flags for the spawn,
    /// merge and quest-claim tips; the later groups' flags stay false until their stages.
    func tutorialSnapshot(isCoveredByOtherUI: Bool, now: Date = Date()) -> TutorialSnapshot {
        var s = TutorialSnapshot()
        s.isMonetizationUnlocked = isMonetizationUnlocked
        s.isCoveredByOtherUI = isCoveredByOtherUI
        s.secondsSinceLastMoment = lastCoachMarkClosedAt.map { now.timeIntervalSince($0) } ?? .infinity
        s.hasFamilySpawnerOnBoard = familySpawnerPosition != nil
        s.hasMergeablePair = findMergeableHintPair() != nil
        s.hasMergedOnce = mergeCount > 0
        s.hasClaimableQuest = quests.activeQuests.contains { $0.isComplete }
        let census = boardTaskCensus
        let open = openOrdersForTutorial
        s.hasPartHeldOrder = open.contains { isPartHeld($0, census: census) }
        s.hasReadyOrder = open.contains { $0.isReady(census: census) }
        s.justDelivered = pendingAfterDeliverTip
        s.justUnheldAnOrderSlot = splitOrderID != nil
        s.boardFullToastJustShown = pendingFrictionTip == .boardFull
        s.itemJustStored = pendingFrictionTip == .firstItemStored
        s.restingSpawnerJustTapped = pendingFrictionTip == .spawnerResting
        // outOfKibbleSheetJustOpened stays false: M11 is the sheet's own line.
        if !hasSeenTutorialMoment(.noMergesLeft) {
            s.hasNoMergeablePairWithSpawnerReady = hasNoMergesLeftWithSpawnerReady
        }
        // Group C (stage 5). Each read is skipped once its tip is seen: the view
        // asks for this snapshot on every redraw.
        if !hasSeenTutorialMoment(.chainViewer) { s.chainItemIsSelected = selectedBoardItemHasChain }
        if !hasSeenTutorialMoment(.firstDailyHandIn) { s.hasClaimableDailyTask = firstClaimableDailyTaskID != nil }
        if !hasSeenTutorialMoment(.toolbox) { s.hasToolboxOnBoard = toolboxPosition != nil }
        if !hasSeenTutorialMoment(.mapAreaAffordable) { s.hasAffordableArea = hasAffordableArea }
        if !hasSeenTutorialMoment(.firstCardPack) { s.hasPendingCardPack = !pendingCardPacks.isEmpty }
        // Only a ready chest: a resting one is never pointed at (D7, spec §5).
        if !hasSeenTutorialMoment(.freeChest) { s.freeChestIsReady = isFreeChestReady }
        if !hasSeenTutorialMoment(.firstBubble) { s.hasBubbledItem = activeBubblePosition != nil }
        // sellVsOrderNudgeApplies stays false: M20 is a toast, not a bubble.
        // Group D (stage 6). The rule checks D7's gate when it decides, at fire
        // time; the board is only scanned while the gate is open and the tip unseen.
        if isMonetizationUnlocked && !hasSeenTutorialMoment(.firstWildcard) {
            s.hasWildcardOnBoard = wildcardPosition != nil
        }
        return s
    }

    // MARK: Group D tip (stage 6, spec §4.2 M22)

    /// The first wildcard tile on the board (M22). One in storage is not on the board.
    private var wildcardPosition: GridPosition? {
        for row in board {
            for cell in row where cell.isUnlocked && cell.item?.chainID == ContentRegistry.wildcardChainID {
                return cell.position
            }
        }
        return nil
    }

    // MARK: Feature tips (stage 5, spec §4.2 group C)

    /// The info bar is showing the "i" for a selected item: the very condition the
    /// bar uses to draw that button, so the tip can never outlive the thing it points at.
    private var selectedBoardItemHasChain: Bool { selectedItemInfo?.chainID != nil }

    /// The first daily hand-in task the board can pay for now (M14).
    private var firstClaimableDailyTaskID: UUID? {
        let census = boardTaskCensus
        return unclaimedDailyTasks.first { $0.isStocked(census: census) }?.id
    }

    /// The first toolbox on the board (M15).
    private var toolboxPosition: GridPosition? {
        for row in board {
            for cell in row where cell.isUnlocked && cell.item?.chainID == ContentRegistry.toolboxChainID {
                return cell.position
            }
        }
        return nil
    }

    /// The next Sanctuary area can be built with the materials on hand (M16).
    private var hasAffordableArea: Bool {
        sanctuaryAreas.contains { !$0.costs.isEmpty && isAreaAvailable($0) && canAffordArea($0) }
    }

    /// The first bubble that has not decayed yet (M19).
    private var activeBubblePosition: GridPosition? {
        for row in board {
            for cell in row where cell.isUnlocked {
                if let item = cell.item, item.bubbledAt != nil, !item.isBubbleDecayed() { return cell.position }
            }
        }
        return nil
    }

    /// The player opened the chain viewer from the info bar (M13 done).
    func noteChainViewerOpened() { closeCoachMark(.chainViewer) }

    /// The player opened the map (M16 done), but only when there was something to
    /// build: looking at the map early must not use up "you can build now".
    func noteMapOpened() {
        if hasAffordableArea { closeCoachMark(.mapAreaAffordable) }
    }

    /// The one tip to show now, or nil.
    func nextCoachMark(isCoveredByOtherUI: Bool, now: Date = Date()) -> TutorialMoment? {
        nextTutorialMoment(snapshot: tutorialSnapshot(isCoveredByOtherUI: isCoveredByOtherUI, now: now),
                           seen: TutorialMoment.seenSet(from: seenTutorialMoments))
    }

    /// The view drew a tip. M3 remembers which card it was about, so that this
    /// card becoming ready can finish it (spec §4.2 M3).
    func noteCoachMarkShown(_ moment: TutorialMoment) {
        guard moment == .orderOnHold else { return }
        shownOnHoldOrderID = coachMarkOrderID(for: moment)
    }

    /// The card the on-hold tip was shown on now has everything it wants.
    var onHoldTipCardIsReady: Bool {
        guard let id = shownOnHoldOrderID, !hasSeenTutorialMoment(.orderOnHold) else { return false }
        let census = boardTaskCensus
        return openOrdersForTutorial.contains { $0.id == id && $0.isReady(census: census) }
    }

    /// M3 is done once its card is ready; M4 (Deliver) follows.
    func finishOnHoldTipIfItsCardIsReady() {
        if onHoldTipCardIsReady { closeCoachMark(.orderOnHold) }
    }

    /// The board cells a tip points at, in order (the merge tip's hand slides from the first to the second).
    func coachMarkCells(for moment: TutorialMoment) -> [GridPosition] {
        switch moment {
        case .firstSpawn:
            return familySpawnerPosition.map { [$0] } ?? []
        case .firstMerge:
            return findMergeableHintPair().map { [$0.0, $0.1] } ?? []
        case .spawnerResting:
            return restingSpawnerPosition.map { [$0] } ?? []
        case .noMergesLeft:
            return readyFamilySpawnerPosition.map { [$0] } ?? []
        case .orderOnHold:
            // The tiles the card is holding: the ones the muted highlight is on.
            let census = boardTaskCensus
            guard let order = openOrdersForTutorial.first(where: { isPartHeld($0, census: census) }) else { return [] }
            let held = order.heldState(census: census)
            let keys = Set(zip(order.lines, held.heldCopies).filter { $0.1 > 0 }
                .map { ChainTierKey(chainID: $0.0.chainID, tier: $0.0.tier) })
            return Array(board.flatMap { $0 }.filter { cell in
                guard cell.isUnlocked, let item = cell.item, item.bubbledAt == nil else { return false }
                return keys.contains(ChainTierKey(chainID: item.chainID, tier: item.tier))
            }.prefix(3).map(\.position))
        case .toolbox:
            return toolboxPosition.map { [$0] } ?? []
        case .firstWildcard:
            return wildcardPosition.map { [$0] } ?? []
        case .firstBubble:
            // The bubbled cell itself, never the pop sheet (spec §5).
            return activeBubblePosition.map { [$0] } ?? []
        default:
            return []
        }
    }

    /// The lane card a tip is about, if it is one: an order card, or (M14) the
    /// daily task card. The lane scrolls to it.
    func coachMarkOrderID(for moment: TutorialMoment) -> UUID? {
        let census = boardTaskCensus
        switch moment {
        case .firstDailyHandIn: return firstClaimableDailyTaskID
        case .orderOnHold:  return openOrdersForTutorial.first { isPartHeld($0, census: census) }?.id
        case .firstDeliver: return openOrdersForTutorial.first { $0.isReady(census: census) }?.id
        case .afterDeliver: return lastDeliveredOrderID
        case .splitWarning: return splitOrderID
        default:            return nil
        }
    }

    /// Held copies per line of every open order, for spotting a merge that
    /// takes a held animal away. Nil once the split tip has been seen, so the
    /// game does not do this work for nothing afterwards.
    private func tutorialOrderHeldCopies() -> [UUID: [Int]]? {
        guard !hasSeenTutorialMoment(.splitWarning) else { return nil }
        let census = boardTaskCensus
        return Dictionary(openOrdersForTutorial.map { ($0.id, $0.heldState(census: census).heldCopies) },
                          uniquingKeysWith: { first, _ in first })
    }

    /// After a merge: if an open order now holds fewer copies on some line than
    /// before, the player just merged away an animal it was holding (M7).
    private func noteOrderSlotsAfterMerge(before: [UUID: [Int]]?) {
        guard let before, let after = tutorialOrderHeldCopies() else { return }
        for (id, copies) in before {
            guard let now = after[id], zip(copies, now).contains(where: { $1 < $0 }) else { continue }
            splitOrderID = id
            return
        }
    }

    /// A delivery went through: the Deliver tip's job is done, and the first
    /// delivery earns the after-delivery tip on that card (M4, M5).
    private func noteOrderDelivered(_ order: AdoptionOrder) {
        closeCoachMark(.firstDeliver)
        guard !hasSeenTutorialMoment(.afterDeliver) else { return }
        lastDeliveredOrderID = order.id
        pendingAfterDeliverTip = true
    }

    /// Closes a tip (the "×", or the action it teaches): marks it seen and starts the gap.
    func closeCoachMark(_ moment: TutorialMoment, now: Date = Date()) {
        if moment == .afterDeliver { pendingAfterDeliverTip = false }
        if moment == .splitWarning { splitOrderID = nil }
        // Only a tip that was still unseen starts the gap: the game calls this on
        // every spawn, merge and claim, and most of those are not a tip closing.
        guard !hasSeenTutorialMoment(moment) else { return }
        // A tip closing ends the moment of any friction tip waiting behind it.
        pendingFrictionTip = nil
        markTutorialMomentSeen(moment)
        lastCoachMarkClosedAt = now
    }

    /// The opening lessons are behind the player: spawn and merge are both seen.
    /// The "Make it yours" sheet waits for this instead of the old tutorial step.
    var isOpeningTutorialDone: Bool {
        hasSeenTutorialMoment(.firstSpawn) && hasSeenTutorialMoment(.firstMerge)
    }

    /// "Skip tips" (owner Q1): marks the whole core group seen.
    func skipTutorialTips() {
        TutorialMoment.coreGroup.forEach(markTutorialMomentSeen)
    }

    /// The old tutorial and nudge kept their "done" flags in `UserDefaults`. Read
    /// them once at load into the new seen-set; the keys are left alone so a
    /// downgrade still works (§6.3 item 6).
    private func mergeLegacyTutorialFlags() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.legacyTutorialCompletedKey) { skipTutorialTips() }
        if defaults.bool(forKey: Self.sellVsOrderNudgeShownKey) { markTutorialMomentSeen(.sellVsOrder) }
    }

    /// Phase 2c §5: the first time the player selects a mid-tier item with no
    /// matching order, surface the sell-vs-order tradeoff via toast — the sell
    /// button already shows both numbers (§5's other requirement), but a player
    /// who never opens the info panel could otherwise miss the choice entirely.
    ///
    /// M20 of the context tutorial (stage 5): same trigger and words, but the
    /// "shown once" flag lives in `seenTutorialMoments` with the other tips (the
    /// old `UserDefaults` key is only read at load, `mergeLegacyTutorialFlags`),
    /// and "an order wants it" now looks at every line of a basket, not the first
    /// (spec §10 item 6).
    private func maybeShowSellVsOrderNudge(at pos: GridPosition) {
        guard !hasSeenTutorialMoment(.sellVsOrder) else { return }
        guard let item = boardState.item(at: pos),
              item.chain?.category == .animal,
              sellVsOrderNudgeTierRange.contains(item.tier) else { return }
        func wants(_ order: AdoptionOrder) -> Bool {
            !order.isClaimed && !order.isComplete
                && order.lines.contains { $0.chainID == item.chainID && $0.tier == item.tier }
        }
        let hasMatchingOrder = adoptionOrders.contains(where: wants)
            || (urgentOrder.map(wants) ?? false)
        guard !hasMatchingOrder else { return }
        markTutorialMomentSeen(.sellVsOrder)
        let sell = sellValue(forTier: item.tier)
        let order = orderValue(forTier: item.tier)
        enqueueToast(Toast(kind: .info(
            "No order wants this yet — sell for +\(sell), or hold out for an order (+\(order))"
        )))
    }

    // MARK: Power-up selection and application

    /// Selects or deselects a power-up slot in `powerUpInventory`.
    /// Also clears `selectedCell` so the board selection and power-up selection don't fight.
    func powerUpSlotTapped(_ slot: Int) {
        guard slot < inventoryStore.powerUpInventory.count,
              inventoryStore.powerUpInventory[slot] != nil else {
            selectedPowerUpSlot = nil
            return
        }
        if selectedPowerUpSlot == slot {
            selectedPowerUpSlot = nil
        } else {
            selectedPowerUpSlot = slot
            selectedCell = nil
        }
    }

    /// Rolls the effect for a sub-object that has just been merged to its top
    /// tier, consuming that family's accumulated pity (Task 2.2).
    /// `chainID` is the sub-object chain, e.g. `subobject.hamster`.
    private func rollRarityForCompletedSubObject(chainID: ChainID) -> SubObjectRarity {
        let speciesRaw = chainID.replacingOccurrences(of: "subobject.", with: "")
        var pityState = pityStates[speciesRaw] ?? PityState()
        let rarity = SubObjectSystem.rollPowerUpRarity(
            pityState: &pityState,
            pityTimerReduction: cachedActiveBonuses.pityTimerReduction
        )
        pityStates[speciesRaw] = pityState
        return rarity
    }

    /// A family's own sub-object completion has a chance to award its active
    /// superpower piece instead of a normal rarity roll, once that family has
    /// reached the unlock tier (checkSuperpowerUnlock's existing gate — reused here
    /// as a drop-eligibility gate, not a permanent-ability flag). Doesn't touch
    /// pity — sits alongside the two non-pity-resetting rarity outcomes.
    /// `chainID` is the sub-object chain, e.g. `subobject.cat`.
    private func maybeGrantSuperpowerPiece(fromCompletedSubObject chainID: ChainID) -> AnimalSpecies? {
        let speciesRaw = chainID.replacingOccurrences(of: "subobject.", with: "")
        guard let species = AnimalSpecies(rawValue: speciesRaw),
              species.superpower.isActive,
              unlockedSuperpowerSpecies.contains(species.rawValue) else { return nil }
        guard Double.random(in: 0..<1) < 0.15 else { return nil }
        return species
    }

    /// Puts `item` on a free board cell, falling back to inventory when the board
    /// is full. Returns false only if both are full, in which case the player is told.
    @discardableResult
    func placeOrBankItem(_ item: BoardItem) -> Bool {
        if let target = emptyUnlockedCells.randomElement() {
            boardState.setItem(item, at: target.position)
            recalcBoardIsFull()
            return true
        }
        if inventoryStore.addItem(item) { return true }
        triggerToast(.inventoryFull)
        return false
    }

    /// Places one recirculated board item: a random unlocked animal chain at
    /// `deepestUnlockedTier - tierOffset`, floored at 0.
    ///
    /// This is the payload behind the Board Item Grant power-up (Task 2.2) and the
    /// chest rewards (Task 2.3b) — deliberately *items*, not kibble, so the payout
    /// can't be farmed against the per-tap spawn price the way the old +20 kibble
    /// Spawner Refill could.
    /// `cap` is the recirculation ceiling to apply. Smile bundles (§2) pass a
    /// lower one than the chests — see `smileBundleMaxItemTier` for why.
    @discardableResult
    func grantRecirculatedBoardItem(tierOffset: Int = recirculationTierOffset,
                                    cap: Int = recirculationMaxItemTier) -> BoardItem? {
        let chainID = ContentRegistry.randomChainID(in: .animal, from: progression.unlockedChainIDs)
            ?? progression.unlockedAnimalChainIDs.first
            ?? ContentRegistry.animalChainID(.dog)
        let maxTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? 0
        let tier = min(max(0, deepestUnlockedTier - tierOffset),
                       cap,
                       maxTier)
        let item = BoardItem(chainID: chainID, tier: tier)
        return placeOrBankItem(item) ? item : nil
    }

    /// Applies the currently selected power-up to the family spawner at `pos`.
    /// Consumes the power-up from inventory and shows a toast.
    func applyPowerUpToSpawner(at pos: GridPosition) {
        guard let slot = selectedPowerUpSlot,
              let powerUpItem = inventoryStore.powerUpInventory[slot],
              var producer = boardState.producer(at: pos),
              producer.level == .familySpawner else {
            selectedPowerUpSlot = nil
            return
        }
        guard let effect = SubObjectSystem.powerUpEffect(for: powerUpItem) else {
            selectedPowerUpSlot = nil
            return
        }

        let applied = SubObjectSystem.applyPowerUp(effect: effect, to: &producer, viewModel: self,
                                                    powerUpDurationBonus: cachedActiveBonuses.powerUpDurationBonus)
        boardState.setProducer(producer, at: pos)
        selectedPowerUpSlot = nil

        guard applied else {
            // grantRecirculatedBoardItem() already surfaced an .inventoryFull toast.
            // Leave the power-up in inventory rather than consume it for nothing.
            return
        }

        inventoryStore.powerUpInventory[slot] = nil

        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()

        let message: String
        switch effect {
        case .speedBurst:      message = "⚡ Speed Burst activated!"
        case .boardItemGrant:  message = "🐾 Board item delivered!"
        case .highTierDrop:    message = "⭐ High-Tier Drop guaranteed!"
        case .mapSupplies:     message = "🪵 Map Supplies added!"
        }
        enqueueToast(Toast(kind: .info(message)))
    }

    /// Coin payout `convertSelectedPowerUpToCoins()` would grant right now, for
    /// the Supplies tab to preview on its button. `nil` when nothing is selected.
    var selectedPowerUpCoinValue: Int? {
        guard let slot = selectedPowerUpSlot,
              let item = inventoryStore.powerUpInventory[slot] else { return nil }
        return item.rarity?.coinValue
    }

    /// Cashes in the selected power-up for coins instead of applying it to a
    /// spawner. The only sink for a rolled effect the player doesn't want (or
    /// has nowhere to apply) — previously there was none, so unwanted power-ups
    /// could only ever pile up.
    func convertSelectedPowerUpToCoins() {
        guard let slot = selectedPowerUpSlot,
              let item = inventoryStore.powerUpInventory[slot],
              let rarity = item.rarity else {
            selectedPowerUpSlot = nil
            return
        }
        inventoryStore.powerUpInventory[slot] = nil
        selectedPowerUpSlot = nil
        earnCoins(rarity.coinValue)
        SoundManager.shared.playButtonTap()
        HapticManager.shared.lightTap()
        enqueueToast(Toast(kind: .info("+\(rarity.coinValue) Coins")))
    }

    func attemptMergeOrMove(from: GridPosition, to: GridPosition) {
        guard from != to,
              to.row >= 0, to.row < rows, to.col >= 0, to.col < cols,
              boardState.isUnlocked(at: from),
              boardState.isUnlocked(at: to) else { return }

        // Tier B settle-on-input (Spec_BoardAnimation_Draft.md §8c, task 8.2):
        // the model is authoritative and the animation yields. Any implosion
        // still in flight into a cell this action names — dragging the hidden
        // result away, or dropping onto it — is dropped before the action runs.
        // Its delayed removal Task removes by id, so it then does nothing.
        mergeImplosions.removeAll { $0.to == from || $0.to == to }

        if let srcProducer = boardState.producer(at: from) {
            let dstProducer = boardState.producer(at: to)
            let dstItem     = boardState.item(at: to)
            apply(computeProducerOutcome(from: from, to: to, srcProducer: srcProducer,
                                          dstProducer: dstProducer, dstItem: dstItem))
            return
        }

        guard let srcItem = boardState.item(at: from), srcItem.bubbledAt == nil else { return }
        guard !boardState.hasProducer(at: to) else { return }

        if let dstItem = boardState.item(at: to) {
            if srcItem.chain?.category == .superpower {
                // Active-superpower piece spent on a target — a distinct merge outcome,
                // not an animal-family upgrade, so it skips the score/XP/bubble/
                // checkSuperpowerUnlock pipeline below entirely.
                apply(.superpowerPieceSpent(from: from, to: to, pieceChainID: srcItem.chainID, target: dstItem))
                return
            }
            if let outcome = computeMergeOutcome(
                from: from, to: to, srcItem: srcItem, dstItem: dstItem,
                spotlightChainID: quests.spotlightChainID,
                spotlightMultiplierBonus: cachedActiveBonuses.spotlightMultiplierBonus,
                orders: adoptionOrders, urgentOrder: urgentOrder, activeQuests: quests.activeQuests
            ) {
                apply(.merge(outcome))
            } else {
                // Ineligible pair, a bubbled destination that isn't an active
                // same-species, same-level match, or the destination
                // already at its chain's top tier — computeMergeOutcome
                // returns nil for all three (MergeOutcome.swift), matching
                // this swap fallback exactly.
                apply(.itemSwap(from: from, to: to, srcItem: srcItem, dstItem: dstItem))
            }
        } else {
            apply(.itemMove(from: from, to: to, item: srcItem))
        }
    }

    /// Applies a `MergeResult` (Phase D, D2 — see
    /// specs/BoardStateManager_Phase_D_Plan.md) to the board and the rest of
    /// the ViewModel's state. Grown one case at a time alongside `MergeResult`
    /// itself — see that enum's own doc comment in MergeResult.swift.
    ///
    /// Deliberately not one shared tail after a single `switch`: the producer
    /// cases and `.merge` have different tail behavior (see `finishProducerAction()`
    /// and the `.merge` case below), and forcing them through the same
    /// post-switch code was exactly the kind of subtle behavior change this
    /// extraction is trying to avoid — caught while adding `.merge` here,
    /// before it shipped.
    func apply(_ result: MergeResult) {
        switch result {
        case .producerUpgrade(let from, let to, let newLevel):
            boardState.setProducer(ProducerTile(level: newLevel), at: to)
            boardState.setProducer(nil, at: from)
            animatingCell = to
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                self.animatingCell = nil
            }
            finishProducerAction()
        case .producerSwap(let from, let to, let srcProducer, let dstProducer):
            boardState.setProducer(srcProducer, at: to)
            boardState.setProducer(dstProducer, at: from)
            finishProducerAction()
        case .producerMove(let from, let to, let producer):
            boardState.setProducer(producer, at: to)
            boardState.setProducer(nil, at: from)
            finishProducerAction()
        case .producerBlocked:
            finishProducerAction()
        case .merge(let outcome):
            applyMergeOutcome(outcome)
        case .superpowerPieceSpent(let from, let to, let pieceChainID, let target):
            if applySuperpowerMerge(pieceChainID: pieceChainID, at: to, target: target) {
                boardState.clearItem(at: from)
                recalcBoardIsFull()
                SoundManager.shared.playQuestClaim()
                HapticManager.shared.successPattern()
            }
        case .itemSwap(let from, let to, let srcItem, let dstItem):
            boardState.setItem(srcItem, at: to)
            boardState.setItem(dstItem, at: from)
        case .itemMove(let from, let to, let item):
            boardState.setItem(item, at: to)
            boardState.clearItem(at: from)
            recalcBoardIsFull()
        }
    }

    /// Shared tail for every producer-branch `MergeResult` case, including
    /// `.producerBlocked`. Every other occupancy-changing board write in this
    /// file recalculates the cached emptyUnlockedCells/boardIsFull afterward
    /// — the producer branch was the one exception, letting a later spawn
    /// overwrite the producer the player just placed. Ported verbatim from
    /// attemptMergeOrMove's old inline producer branch, including running
    /// unconditionally even for `.producerBlocked` — that's an existing
    /// quirk, not something this refactor introduced or is fixing.
    private func finishProducerAction() {
        recalcBoardIsFull()
        selectedCell = nil
    }

    /// The `.merge` case's full effect cascade — ported verbatim from
    /// attemptMergeOrMove's old inline eligible-merge branch, substituting
    /// `outcome`'s precomputed facts (MergeOutcome.swift's `computeMergeOutcome`)
    /// for what used to be local variables computed inline. Everything below
    /// the initial board write is exactly the procedural tail
    /// specs/BoardStateManager_Phase_D_Plan.md §3 calls for: `computeMergeOutcome`
    /// only decided the deterministic facts (score/XP, tier, bubble
    /// *eligibility*), not the passive-power cascade or the actual bubble
    /// roll, both of which stay here, unchanged, reading post-mutation state
    /// and rolling their own randomness exactly as before.
    private func applyMergeOutcome(_ outcome: MergeOutcome) {
        // Nine Lives snapshot — captured before the board state changes, but
        // not assigned to preMoveSnapshot until the very end of this merge.
        // Assigning it now would immediately self-invalidate via board's
        // didSet, since this merge performs several more board mutations below.
        let preMergeBoard     = board
        let preMergeInventory = inventoryStore.inventory
        // For the order lesson: which animals each open order holds, before this merge.
        let orderHeldBefore   = tutorialOrderHeldCopies()
        // For the bubble tip: was the merge dropped onto a bubbled animal (M19 done)?
        let mergedOntoBubble  = boardState.item(at: outcome.to)?.bubbledAt != nil
        // For the wildcard tip: was the dragged piece a wildcard (M22 done)?
        let usedAWildcard     = boardState.item(at: outcome.from)?.chainID == ContentRegistry.wildcardChainID

        // Tier B (Spec_BoardAnimation_Draft.md §8, task 8.1): record the two
        // source items for the view while the board is still pre-merge. Nothing
        // reads this list yet; the Tier A pulse below is unchanged.
        var implosionRecorded = false
        if let sourceItem = boardState.item(at: outcome.from),
           let targetItem = boardState.item(at: outcome.to) {
            let implosion = MergeImplosion(from: outcome.from, to: outcome.to,
                                           sourceItem: sourceItem, targetItem: targetItem)
            mergeImplosions.append(implosion)
            implosionRecorded = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(mergeImplosionDuration))
                // By id, so a record already removed — including one settled
                // by attemptMergeOrMove (task 8.2) — is a no-op.
                guard self.mergeImplosions.contains(where: { $0.id == implosion.id }) else { return }
                self.mergeImplosions.removeAll { $0.id == implosion.id }
                // Task 8.3: the Tier A pop waits for the implosion to end.
                self.popCell(outcome.to)
            }
        }

        boardState.setItem(BoardItem(chainID: outcome.resultChainID, tier: outcome.resultTier), at: outcome.to)
        boardState.clearItem(at: outcome.from)
        SoundManager.shared.playMerge()
        HapticManager.shared.mediumImpact()

        score += outcome.scoreDelta
        grantXP(outcome.xpDelta)

        if outcome.isTopTierCompletion {
            triggerTopTierCelebration(chainID: outcome.resultChainID)
        } else if outcome.mergedSpecies != nil {
            // maybeBubbleMergedItem re-derives eligibility itself (and rolls
            // bubbleChance on top of it) — computeMergeOutcome's isBubbleEligible
            // is informational/testable, not consumed here. See the Phase D
            // doc §3's "second instance" note on why that gate can't move into
            // the pure step.
            maybeBubbleMergedItem(at: outcome.to)
        }

        mergeCount += 1
        closeCoachMark(.firstMerge)
        if mergedOntoBubble { closeCoachMark(.firstBubble) }
        if usedAWildcard { closeCoachMark(.firstWildcard) }
        closeBoardFullTipAfterAction()
        noteOrderSlotsAfterMerge(before: orderHeldBefore)
        lastMergeTimestamp = Date().timeIntervalSince1970
        if let sp = outcome.mergedSpecies { lastMergedSpeciesRaw = sp.rawValue }
        recalcBoardIsFull()
        updateAllAfterMerge(chainID: outcome.resultChainID, tier: outcome.resultTier)
        if let sp = outcome.mergedSpecies { checkSuperpowerUnlock(species: sp, tier: outcome.resultTier) }
        applyPassivePowers(mergedSpecies: outcome.mergedSpecies, mergePos: outcome.to, emptyPos: outcome.from)

        // Power-up routing: power-up chain items and completed sub-objects (tier 3)
        // are auto-moved to power-up inventory rather than left on the board.
        let mergedChain = ContentRegistry.shared.chain(outcome.resultChainID)
        let isCompletedSubObject = mergedChain?.category == .subObject
            && outcome.resultTier == mergedChain?.maxTier
        if isCompletedSubObject, let sp = maybeGrantSuperpowerPiece(fromCompletedSubObject: outcome.resultChainID) {
            boardState.clearItem(at: outcome.to)
            let piece = BoardItem(chainID: ContentRegistry.superpowerChainID(sp), tier: 0)
            let banked = inventoryStore.addItem(piece)
            recalcBoardIsFull()
            SoundManager.shared.playQuestClaim()
            HapticManager.shared.successPattern()
            if banked {
                enqueueToast(Toast(kind: .info("\(sp.superpower.name) found! Check your Supplies.")))
            } else {
                // Storage was full when this rare piece landed. It has no coin
                // value of its own, so fall back to the same rare-tier payout as
                // a completed sub-object below, rather than destroying it
                // silently while telling the player it succeeded (found in review).
                earnCoins(SubObjectRarity.highTierDrop.coinValue)
                enqueueToast(Toast(kind: .info("Supplies full — converted to +\(SubObjectRarity.highTierDrop.coinValue) Coins")))
            }
        } else if mergedChain?.category == .powerUp || isCompletedSubObject {
            if var powerUpItem = boardState.item(at: outcome.to) {
                // Task 2.2: the effect is rolled here, once, consuming the
                // family's accumulated pity — not chosen by the player
                // stopping at a particular tier.
                if isCompletedSubObject {
                    powerUpItem.rarity = rollRarityForCompletedSubObject(chainID: outcome.resultChainID)
                }
                boardState.clearItem(at: outcome.to)
                let banked = inventoryStore.addItem(powerUpItem)
                recalcBoardIsFull()
                SoundManager.shared.playQuestClaim()
                HapticManager.shared.successPattern()
                let msg: String
                switch (banked, powerUpItem.rarity) {
                case (false, let rolled?):
                    // The 6 Supplies slots were full (a completed ball is never
                    // filed in animal storage). Previously this destroyed the
                    // completed sub-object while still reporting success (found
                    // in review) — now it always has somewhere to go.
                    earnCoins(rolled.coinValue)
                    msg = "Supplies full — converted to +\(rolled.coinValue) Coins"
                case (true, let rolled?):
                    msg = "\(rolled.displayName) ready! Check your Supplies."
                default:
                    msg = "Power-up earned! Check your Supplies."
                }
                enqueueToast(Toast(kind: .info(msg)))
            }
        }

        // No implosion recorded (cannot normally happen): pop at once, as before.
        if !implosionRecorded { popCell(outcome.to) }
        preMoveSnapshot = BoardSnapshot(board: preMergeBoard, inventory: preMergeInventory)
    }

    func sendBoardItemToInventory(from pos: GridPosition) {
        guard !boardState.hasProducer(at: pos) else { return }
        guard let item = boardState.item(at: pos) else { return }
        // A currency item dragged to storage collects instead of vanishing
        // into a category that never actually holds one (Phase 4, Task 4.1).
        if collectCurrencyItem(at: pos) { return }
        // A completed sub-object is cashed in for coins, not filed as an
        // animal (the animal inventory is the wrong home for it).
        if collectCompletedSubObject(at: pos) { return }
        if inventoryStore.addItem(item) {
            boardState.clearItem(at: pos)
            recalcBoardIsFull()
            noteItemStored()
        } else {
            triggerToast(.inventoryFull)
        }
    }

    func storeSelectedItemToInventory() {
        guard let pos = selectedCell, let item = boardState.item(at: pos) else { return }
        if collectCurrencyItem(at: pos) { return }
        if collectCompletedSubObject(at: pos) { return }
        if inventoryStore.addItem(item) {
            boardState.clearItem(at: pos)
            selectedCell = nil
            recalcBoardIsFull()
            noteItemStored()
        } else {
            triggerToast(.inventoryFull)
        }
    }

    /// Sells the animal on the currently selected cell for coins.
    func sellSelectedAnimal() {
        guard let pos = selectedCell,
              pos.row < board.count,
              pos.col < (board.first?.count ?? 0),
              !boardState.hasProducer(at: pos),
              let item = boardState.item(at: pos),
              item.chain?.category == .animal else { return }
        let value = sellValue(forTier: item.tier)
        boardState.clearItem(at: pos)
        earnCoins(value)
        selectedCell = nil
        recalcBoardIsFull()
        closeBoardFullTipAfterAction()
        SoundManager.shared.playButtonTap()
        HapticManager.shared.lightTap()
        enqueueToast(Toast(kind: .info("+\(value) Coins")))
    }

    /// Called after every merge that deepens `deepestUnlockedTier`. Unlocks any
    /// rows whose required merge tier has been reached.
    func checkTierUnlock() {
        for (row, requiredTier) in boardRowUnlockTiers {
            guard deepestUnlockedTier >= requiredTier else { continue }
            guard board.indices.contains(row) else { continue }
            let alreadyUnlocked = board[row].allSatisfy { $0.isUnlocked }
            guard !alreadyUnlocked else { continue }
            for col in 0..<cols {
                boardState.setUnlocked(true, at: GridPosition(row: row, col: col))
            }
            newlyUnlockedCell = GridPosition(row: row, col: 0)
            recalcBoardIsFull()
            SoundManager.shared.playCellUnlock()
            HapticManager.shared.successPattern()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { showUnlockBanner = true }
            unlockBannerGeneration += 1
            let unlockGeneration = unlockBannerGeneration
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                guard self.unlockBannerGeneration == unlockGeneration else { return }
                withAnimation(.easeOut(duration: 0.4)) { self.showUnlockBanner = false }
            }
        }
    }

    // MARK: Top-tier celebration

    /// "Sanctuary Ambassador!" is an animal-chain milestone — reaching the top tier
    /// of a family. Guarded here (not just internally) because completing a
    /// sub-object or, as of Phase 4, a currency item also fires the generic
    /// `next == maxTier` check at the merge call site; neither should show this
    /// banner or grant its rewards on top of their own completion handling.
    func triggerTopTierCelebration(chainID: ChainID) {
        guard ContentRegistry.shared.chain(chainID)?.category == .animal else { return }
        ambassadors += 1
        ambassadorQuestProgress += 1
        earnCoins(coinsPerAmbassadorMerge + cachedActiveBonuses.coinsPerAmbassador)
        // Drop a toolbox so reaching ambassador tier feeds building materials —
        // kibble is earned via the regen timer, dog tags, quests, and IAP only.
        placeToolbox()
        // Check whether the new ambassador count triggers a Sanctuary Star milestone.
        MilestoneManager.shared.checkMilestones(stars: ambassadors)
        kibbleEngine.dogTags += 5
        grantXP(100)
        ambassadorBannerChainID = chainID
        withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) {
            showAmbassadorBanner = true
        }
        ambassadorBannerGeneration += 1
        let ambassadorGeneration = ambassadorBannerGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard self.ambassadorBannerGeneration == ambassadorGeneration else { return }
            withAnimation(.easeOut(duration: 0.4)) { self.showAmbassadorBanner = false }
        }
    }

    func dismissAmbassadorBanner() {
        ambassadorBannerGeneration += 1   // invalidate any pending auto-dismiss too
        withAnimation(.easeOut(duration: 0.3)) { showAmbassadorBanner = false }
    }

    // MARK: Bubble mechanic (Phase 4, Task 4.4)

    /// Rolls whether the item just placed at `pos` gets bubbled instead of
    /// landing normally. Called only for below-top-tier animal merges — top
    /// tier has its own Ambassador celebration and is excluded at the call site.
    private func maybeBubbleMergedItem(at pos: GridPosition) {
        guard let item = boardState.item(at: pos), item.tier >= bubbleMinTier else { return }
        guard isBubbleEligibleForQuestOrOrder(
            chainID: item.chainID, tier: item.tier,
            orders: adoptionBoardCoordinator.adoptionOrders,
            urgentOrder: adoptionBoardCoordinator.urgentOrder,
            quests: quests.activeQuests
        ) else { return }
        guard Double.random(in: 0..<1) < bubbleChance else { return }
        boardState.setBubbledAt(Date().timeIntervalSince1970, at: pos)
    }

    /// True when `pos` holds a bubble that hasn't decayed yet — the View
    /// routes a tap here to the pop sheet instead of the normal tap flow.
    func isActiveBubble(at pos: GridPosition) -> Bool {
        guard let item = boardState.item(at: pos), item.bubbledAt != nil else { return false }
        return !item.isBubbleDecayed()
    }

    /// Auto-collects a fully-decayed bubble for its lesser (never zero) coin
    /// value. Returns `false` for anything that isn't a decayed bubble, so
    /// callers can chain it into their own tap-dispatch without a separate guard.
    @discardableResult
    func collectDecayedBubbleIfAny(at pos: GridPosition) -> Bool {
        guard let item = boardState.item(at: pos),
              item.bubbledAt != nil, item.isBubbleDecayed() else { return false }
        let value = max(1, Int((Double(animalSellValue(tier: item.tier)) * bubbleDecayFloor).rounded()))
        boardState.clearItem(at: pos)
        if selectedCell == pos { selectedCell = nil }
        closeCoachMark(.firstBubble)   // the bubble ran out: the tip's other way to end
        earnCoins(value)
        enqueueToast(Toast(kind: .info("Bubble decayed — collected +\(value) Coins")))
        SoundManager.shared.playButtonTap()
        recalcBoardIsFull()
        persist()
        return true
    }

    /// Whether the bubble sheet may offer its paid pops (a rewarded ad or a Dog
    /// Tag spend). Both are monetization surfaces, so D7 keeps them hidden until
    /// `isMonetizationUnlocked`, the same rule the spawner-cooldown skip follows
    /// (`requestSpawnerSkip`). Before then a bubble can still be merged free or
    /// left to decay into coins.
    var isBubblePopOfferAvailable: Bool { isMonetizationUnlocked }

    /// Pops the bubble at `pos` for full value, spending Dog Tags. Does nothing
    /// before D7's gate opens (`isBubblePopOfferAvailable`).
    func popBubbleWithDogTags(at pos: GridPosition) {
        guard isBubblePopOfferAvailable,
              let item = boardState.item(at: pos), item.bubbledAt != nil else { return }
        let cost = bubblePopDogTagCost(tier: item.tier)
        guard kibbleEngine.dogTags >= cost else { return }
        kibbleEngine.dogTags -= cost
        updateAllAfterSpend(kind: .dogTags, amount: cost)
        boardState.setBubbledAt(nil, at: pos)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        enqueueToast(Toast(kind: .info("Bubble popped!")))
        persist()
    }

    /// Pops the bubble at `pos` for full value via a rewarded ad — shares the
    /// kibble-refill sheet's daily ad-watch cap rather than a separate one
    /// (Merge2_Reference_Blueprint.md measures bubble pops at ~3/day against
    /// kibble's 4/day; sharing one pool is a deliberate simplification).
    /// Does nothing before D7's gate opens (`isBubblePopOfferAvailable`).
    func popBubbleWithAd(at pos: GridPosition, provider: RewardedAdProvider = StubAdProvider()) {
        guard isBubblePopOfferAvailable, boardState.item(at: pos)?.bubbledAt != nil else { return }
        kibbleEngine.watchRewardedAd(provider: provider) { [weak self] in
            guard let self else { return }
            self.boardState.setBubbledAt(nil, at: pos)
            SoundManager.shared.playQuestClaim()
            HapticManager.shared.successPattern()
            self.enqueueToast(Toast(kind: .info("Bubble popped!")))
            self.persist()
        }
    }

    // MARK: Ambassador Collection Quest

    let ambassadorQuestGoal      = 3
    /// Phase 2c: a one-off milestone for merging three chains to the top — days of
    /// work — so it pays about half a day of order income rather than one order.
    let ambassadorQuestCoinReward = 2_500

    var ambassadorQuestReady: Bool { ambassadorQuestProgress >= ambassadorQuestGoal }

    func claimAmbassadorQuest() {
        guard ambassadorQuestReady else { return }
        // Remove the 3 ambassador-tier animal tiles from the board
        var removed = 0
        outer: for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPosition(row: r, col: c)
                guard let item = boardState.item(at: pos),
                      item.isTopTier,
                      item.chain?.category == .animal else { continue }
                boardState.clearItem(at: pos)
                removed += 1
                if removed >= ambassadorQuestGoal { break outer }
            }
        }
        ambassadorQuestProgress -= ambassadorQuestGoal   // carry overflow into next cycle
        earnCoins(ambassadorQuestCoinReward)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        if removed > 0 { recalcBoardIsFull() }
        enqueueToast(Toast(kind: .info("Ambassador trio claimed! +\(ambassadorQuestCoinReward) Coins")))
        persist()
    }

    // MARK: XP & Levelling

    func grantXP(_ amount: Int) {
        let rewards = progression.grantXP(amount)
        for reward in rewards {
            if let p = reward.newSupplyProducer { placeProducerReward(p) }
            if reward.bonusKibble > 0 { kibbleEngine.kibble += reward.bonusKibble }
            if let pack = reward.cardPack { earnCardPack(pack) }
        }
        if !rewards.isEmpty {
            // KibbleEngine.playerLevel mirrors PlayerProgression.playerLevel (see its
            // doc comment) so effectiveRegenCap can raise at level 10 without a
            // circular dependency — must be kept in sync on every level-up, not just
            // at load time via restore(from:).
            kibbleEngine.playerLevel = progression.playerLevel
        }
    }

    /// Re-points the kibble-full notification at the current time-to-full, or
    /// leaves it cancelled when the bag is already full. The only way the
    /// board layer schedules this — `MergeBoardView`'s backgrounding pass and
    /// `finishSpawn` both call it rather than repeating the two-line dance,
    /// which is how one of them came to be computing it against the wrong
    /// cap. `KibbleEngine.tick` schedules its own from inside the engine, off
    /// the same `secondsUntilKibbleFull`.
    func rescheduleKibbleFullNotification() {
        guard let secs = kibbleEngine.secondsUntilKibbleFull(
            bonusPerRegen: cachedActiveBonuses.kibblePerRegen) else { return }
        NotificationManager.shared.scheduleKibbleFull(secondsUntilFull: secs)
    }

    // MARK: Inventory wrappers (board-side of cross-boundary operations)

    @discardableResult
    func addToInventory(_ item: BoardItem) -> Bool {
        inventoryStore.addItem(item)
    }

    func inventorySlotTapped(_ slot: Int) {
        inventoryStore.inventorySlotTapped(slot)
    }

    func placeSelectedInventoryItemOnBoard() {
        guard inventoryStore.selectedInventorySlot != nil else { return }
        let empty = emptyUnlockedCells
        guard let target = empty.first else { triggerToast(.boardFull); return }
        guard let item = inventoryStore.consumeSelectedInventoryItem() else { return }
        boardState.setItem(item, at: target.position)
        recalcBoardIsFull()
    }

    func unlockInventoryRow1() {
        inventoryStore.unlockRow1(deductingFrom: &kibbleEngine.dogTags)
        persist()
    }

    func unlockInventoryRow2() {
        inventoryStore.unlockRow2(deductingFrom: &kibbleEngine.dogTags)
        persist()
    }

    @discardableResult
    func consumeFromToolInventory(chainID: ChainID, tier: Int) -> Bool {
        inventoryStore.consumeFromToolInventory(chainID: chainID, tier: tier)
    }

    func retireProducer(at pos: GridPosition) {
        guard let producer = boardState.producer(at: pos) else { return }
        if inventoryStore.retireProducer(producer, playerLevel: progression.playerLevel) {
            boardState.setProducer(nil, at: pos)
            selectedCell = nil
            recalcBoardIsFull()
            persist()
        } else {
            triggerToast(.inventoryFull)
        }
    }

    func designatedSlotTapped(level: ProducerLevel) {
        inventoryStore.designatedSlotTapped(level: level, playerLevel: progression.playerLevel)
    }

    func overflowSlotTapped(_ slot: Int) {
        inventoryStore.overflowSlotTapped(slot)
    }

    func familySpawnerSlotTapped(species: AnimalSpecies) {
        inventoryStore.familySpawnerSlotTapped(species: species)
    }

    func placeFamilySpawnerOnBoard() {
        guard inventoryStore.selectedFamilySpawnerSpecies != nil else { return }
        let empty = emptyUnlockedCells
        guard let target = empty.first else { triggerToast(.boardFull); return }
        guard let producer = inventoryStore.consumeSelectedFamilySpawner() else { return }
        boardState.setProducer(producer, at: target.position)
        recalcBoardIsFull()
    }

    func placeDesignatedProducerOnBoard() {
        guard inventoryStore.selectedProducerLevel != nil else { return }
        let empty = emptyUnlockedCells
        guard let target = empty.first else { triggerToast(.boardFull); return }
        guard let producer = inventoryStore.consumeSelectedDesignatedProducer() else { return }
        boardState.setProducer(producer, at: target.position)
        recalcBoardIsFull()
    }

    func placeOverflowProducerOnBoard() {
        guard inventoryStore.selectedOverflowProducerSlot != nil else { return }
        guard let (producer, migrated) = inventoryStore.consumeSelectedOverflowProducer(
            playerLevel: progression.playerLevel
        ) else { return }
        if migrated {
            // Migrated to the designated slot — no board placement needed.
            return
        }
        let empty = emptyUnlockedCells
        guard let target = empty.first else {
            // Board is full — put the producer back in overflow.
            let slot = inventoryStore.overflowProducerStorage.indices
                .first(where: { inventoryStore.overflowProducerStorage[$0] == nil })
            if let s = slot { inventoryStore.overflowProducerStorage[s] = producer }
            triggerToast(.boardFull); return
        }
        boardState.setProducer(producer, at: target.position)
        recalcBoardIsFull()
    }

    func countMaterial(chainID: ChainID, tier: Int) -> Int {
        inventoryStore.countMaterial(chainID: chainID, tier: tier)
    }

    // MARK: Toast queue

    /// Adds a toast to the back of the queue. If the queue was empty the
    /// auto-dismiss timer is started immediately for the new front item.
    func enqueueToast(_ toast: Toast) {
        toastQueue.append(toast)
        if toastQueue.count == 1 { scheduleAutoDismiss(id: toast.id) }
    }

    /// Removes the front toast (e.g. on tap-to-dismiss) and chains the
    /// dismiss timer for the next item if one is waiting.
    func dismissCurrentToast() {
        guard !toastQueue.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.2)) { _ = toastQueue.removeFirst() }
        if let next = toastQueue.first { scheduleAutoDismiss(id: next.id) }
    }

    /// Schedules auto-removal of the toast with the given id.
    /// The id check prevents a stale Task from removing a *later* toast
    /// that happened to fill the front slot before the timer fired.
    private func scheduleAutoDismiss(id: UUID) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard self.toastQueue.first?.id == id else { return }
            withAnimation(.easeOut(duration: 0.2)) { _ = self.toastQueue.removeFirst() }
            if let next = self.toastQueue.first { self.scheduleAutoDismiss(id: next.id) }
        }
    }

    enum ToastType { case inventoryFull, boardFull, noKibble }
    func triggerToast(_ type: ToastType) {
        switch type {
        case .inventoryFull: enqueueToast(Toast(kind: .inventoryFull(canMerge: findMergeableHintPair() != nil)))
        case .boardFull:
            noteBoardFullToast()
            enqueueToast(Toast(kind: .boardFull(canMerge: findMergeableHintPair() != nil)))
        case .noKibble:      kibbleEngine.showKibbleSheet = true
        }
    }

    // MARK: Card Pack System

    func earnCardPack(_ type: CardPackType) {
        pendingCardPacks.append(type)
    }

    @discardableResult
    func openNextCardPack() -> [OpenedCard] {
        guard !pendingCardPacks.isEmpty else { return [] }
        closeCoachMark(.firstCardPack)   // the opening the tip teaches
        let packType = pendingCardPacks.removeFirst()
        let drawn = CardRegistry.drawCards(from: packType)
        var opened: [OpenedCard] = []
        for card in drawn {
            let owned = cardInventory[card.id, default: 0]
            if owned > 0 {
                let stars = card.rarity.duplicateStars
                starCount += stars
                opened.append(OpenedCard(definition: card, wasDuplicate: true, starsEarned: stars))
            } else {
                cardInventory[card.id] = 1
                opened.append(OpenedCard(definition: card, wasDuplicate: false, starsEarned: 0))
            }
        }
        lastOpenedCards = opened
        checkAlbumCompletions()
        persist()
        return opened
    }

    func useJoker(for cardID: String) {
        guard let def = CardRegistry.cardsByID[cardID] else { return }
        let owned = cardInventory[cardID, default: 0]
        guard owned == 0 else { return }
        if def.rarity == .rare {
            guard rareJokerCards > 0 else { return }
            rareJokerCards -= 1
        } else {
            guard jokerCards > 0 else { return }
            jokerCards -= 1
        }
        cardInventory[cardID] = 1
        checkAlbumCompletions()
        persist()
    }

    // MARK: Rare cards for kibble (Spec_CardsAndChests.md §4.1)

    /// The missing rares currently on sale for kibble. Empty before the D7 gate
    /// (owner Q5). `now` is injectable so tests never read the wall clock.
    func offeredRareCardIDs(now: Date = Date()) -> [String] {
        guard isMonetizationUnlocked else { return [] }
        return CardRegistry.offeredRareIDs(owned: { cardInventory[$0, default: 0] > 0 }, on: now)
    }

    /// Buys one of today's offered rares for `rareCardKibblePrice`. Refuses a
    /// common, an owned card, a card not on offer, an unaffordable price, or the
    /// D7 gate being shut. Counts as kibble spent for quests (owner Q6). A bought
    /// card counts toward its set exactly like a drawn one.
    @discardableResult
    func purchaseCardWithKibble(_ cardID: String, now: Date = Date()) -> Bool {
        guard offeredRareCardIDs(now: now).contains(cardID),
              kibbleEngine.kibble >= rareCardKibblePrice else { return false }
        kibbleEngine.kibble -= rareCardKibblePrice
        updateAllAfterSpend(kind: .kibble, amount: rareCardKibblePrice)
        cardInventory[cardID] = 1
        checkAlbumCompletions()
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        persist()
        return true
    }

    /// What the next set completed will pay: rung `completedAlbumIDs.count` of
    /// `albumSetRewardRamp` (completion order, Spec_AlbumGrandPrize.md Q6 a).
    /// Kibble is before the Pass bonus.
    var nextAlbumSetReward: AlbumSetReward {
        albumSetReward(forRung: completedAlbumIDs.count)
    }

    private func checkAlbumCompletions() {
        for album in CardRegistry.albums {
            guard !completedAlbumIDs.contains(album.id) else { continue }
            let complete = album.cardIDs.allSatisfy { cardInventory[$0, default: 0] > 0 }
            guard complete else { continue }
            // Rung is read before the append, so the first set completed pays rung 1.
            let reward = nextAlbumSetReward
            completedAlbumIDs.append(album.id)
            kibbleEngine.kibble  += withPassBonus(reward.kibble)
            kibbleEngine.dogTags += reward.dogTags
            earnCoins(reward.coins)
            albumCompleteQueue.append(album)
            if albumCompleteQueue.count == 1 { scheduleAlbumCompleteDismiss(id: album.id) }
        }
    }

    // MARK: Album grand prize (Spec_AlbumGrandPrize.md §4.1, §9)
    //
    // Kept apart from `checkAlbumCompletions()` on purpose: the prize is claimed,
    // not paid on completion, so nothing here runs when a set completes.

    /// Registered sets the player has completed. IDs in `completedAlbumIDs` that
    /// no longer match a registered set are ignored: they neither count nor block.
    var completedSetCount: Int {
        let done = Set(completedAlbumIDs)
        return CardRegistry.albums.filter { done.contains($0.id) }.count
    }

    /// Every registered set is complete.
    var isCollectionComplete: Bool {
        !CardRegistry.albums.isEmpty && completedSetCount == CardRegistry.albums.count
    }

    var isCollectionPrizeClaimed: Bool {
        claimedCollectionPrizeIDs.contains(CardRegistry.collectionPrizeID)
    }

    var isCollectionPrizeClaimable: Bool {
        isCollectionComplete && !isCollectionPrizeClaimed
    }

    /// What the album's collection banner shows (Spec_AlbumGrandPrize.md §4.1
    /// point 4, task 3). Derived; nothing persisted.
    enum CollectionBannerState: Equatable {
        /// Still collecting: `done` of `total` sets complete.
        case collecting(done: Int, total: Int)
        /// Every set complete, prize not yet claimed: show the Claim button.
        case claimable
        /// Prize already paid.
        case claimed
    }

    var collectionBannerState: CollectionBannerState {
        if isCollectionPrizeClaimed { return .claimed }
        if isCollectionComplete { return .claimable }
        return .collecting(done: completedSetCount, total: CardRegistry.albums.count)
    }

    /// Pays the album grand prize once (§9): the check, the record and the payout
    /// happen in this one synchronous call, then the whole state is saved, so a
    /// second tap, a reload or a migration can never pay it again. Returns false,
    /// changing nothing, unless the prize is claimable right now.
    @discardableResult
    func claimCollectionPrize() -> Bool {
        guard isCollectionPrizeClaimable else { return false }
        claimedCollectionPrizeIDs.append(CardRegistry.collectionPrizeID)
        kibbleEngine.kibble  += withPassBonus(albumCollectionPrizeKibble)
        kibbleEngine.dogTags += albumCollectionPrizeDogTags
        earnCoins(albumCollectionPrizeCoins)
        persist()
        return true
    }

    /// Auto-removes the front album-complete card and chains the dismiss timer for
    /// the next one if a second album completed in the same pass. Mirrors
    /// scheduleAutoDismiss's id-guard so a stale Task can't remove a *later* card
    /// that happened to reach the front slot before this timer fired.
    private func scheduleAlbumCompleteDismiss(id: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard self.albumCompleteQueue.first?.id == id else { return }
            self.albumCompleteQueue.removeFirst()
            if let next = self.albumCompleteQueue.first {
                self.scheduleAlbumCompleteDismiss(id: next.id)
            }
        }
    }

    func buyFromStarShop(_ item: StarShopItem) {
        guard starCount >= item.starCost else { return }
        starCount -= item.starCost
        if let pack = item.grantsPack {
            earnCardPack(pack)
        } else {
            switch item {
            case .rareJokerCard: rareJokerCards += 1
            default: break
            }
        }
        persist()
    }

    func ownedCount(in album: CardAlbumDefinition) -> Int {
        album.cardIDs.filter { cardInventory[$0, default: 0] > 0 }.count
    }

    // MARK: Card Trading

    /// Commits the daily card-send reset if the calendar day has changed. Mirrors
    /// KibbleEngine.rollOverExchangeDayIfNeeded — remainingDailyTrades only fakes
    /// the reset for display; without committing it here, cardsSentToday itself
    /// never actually resets and keeps compounding day over day (a send on any
    /// day after the counter first exceeded maxDailyCardSends would immediately
    /// clamp remainingDailyTrades back to 0 for the rest of that day).
    private func rollOverCardSendDayIfNeeded() {
        guard let last = lastCardSendDate, !Calendar.current.isDateInToday(last) else { return }
        cardsSentToday = 0
    }

    func sendDuplicateCard(_ cardID: String, to friend: GameCenterFriend) {
        guard isCardTradingEnabled else { return }
        rollOverCardSendDayIfNeeded()
        guard cardInventory[cardID, default: 0] > 1 else { return }
        guard remainingDailyTrades > 0, gcIsAuthenticated else { return }
        cardInventory[cardID]! -= 1
        let trade = CardTrade(
            cardID: cardID,
            fromPlayerID: gcLocalPlayerID,
            fromDisplayName: gcLocalPlayerAlias,
            toPlayerID: friend.id,
            toDisplayName: friend.displayName,
            sentAt: Date(),
            status: .pending
        )
        pendingOutgoingTrades.append(trade)
        cardsSentToday  += 1
        lastCardSendDate = Date()
        persist()
        Task { @MainActor in
            let uploaded = await CardTradeBackend.upload(trade)
            guard !uploaded else { return }
            // Never reached CloudKit — roll back rather than leave the sender
            // permanently down a card for a trade the recipient can never see.
            self.cardInventory[cardID, default: 0] += 1
            self.pendingOutgoingTrades.removeAll { $0.id == trade.id }
            self.cardsSentToday = max(0, self.cardsSentToday - 1)
            self.enqueueToast(Toast(kind: .info("Trade to \(friend.displayName) failed to send — card returned.")))
            self.persist()
        }
    }

    func claimIncomingTrade(_ trade: CardTrade) {
        // Off: a stored trade stays exactly as it is, for the day trading is turned on.
        guard isCardTradingEnabled else { return }
        guard let idx = pendingIncomingTrades.firstIndex(where: { $0.id == trade.id }) else { return }
        guard !claimedTradeIDs.contains(trade.id) else {
            // Already granted locally — the CloudKit record must still be
            // pending (markClaimed never confirmed) and got re-fetched.
            // Drop it silently rather than grant the card a second time.
            pendingIncomingTrades.remove(at: idx)
            return
        }
        // `refreshIncomingTrades` already rejects unregistered cardIDs and
        // untrusted senders before a trade ever reaches `pendingIncomingTrades`,
        // but that check only ever ran once, at fetch time — it never re-runs
        // against what's already sitting in the array. A record persisted from
        // a save written before these checks existed (see CardTrading.swift
        // SECURITY note), or one whose sender was unfriended after it was
        // fetched, must not be granted just because it made it into the array
        // once. Re-validate both here, at the point inventory actually changes.
        guard trade.cardDefinition != nil,
              gcFriends.contains(where: { $0.id == trade.fromPlayerID }) else {
            pendingIncomingTrades.remove(at: idx)
            persist()
            return
        }
        pendingIncomingTrades.remove(at: idx)
        claimedTradeIDs = appendCapped(trade.id, to: claimedTradeIDs, cap: maxClaimedTradeIDs)
        cardInventory[trade.cardID, default: 0] += 1
        checkAlbumCompletions()
        persist()
        Task { await CardTradeBackend.markClaimed(tradeID: trade.id) }
    }

    @discardableResult
    func convertAllDuplicatesToStars() -> Int {
        var total = 0
        for def in CardRegistry.allCards {
            let count = cardInventory[def.id, default: 0]
            guard count > 1 else { continue }
            let extras = count - 1
            cardInventory[def.id] = 1
            total += extras * def.rarity.duplicateStars
        }
        starCount += total
        if total > 0 { persist() }
        return total
    }

    func refreshIncomingTrades() async {
        guard isCardTradingEnabled, gcIsAuthenticated, !isRefreshingIncomingTrades else { return }
        isRefreshingIncomingTrades = true
        defer { isRefreshingIncomingTrades = false }
        // The public CloudKit database lets any authenticated iCloud user write a
        // CardTrade record naming any toPlayerID — see the SECURITY note atop
        // CardTrading.swift. Cross-checking the sender against the current Game
        // Center friends list is a client-side backstop for that, not a complete
        // one: fromPlayerID is a plain string on a record that may be publicly
        // readable (see the SECURITY note's "World: Read" option), so a
        // sufficiently motivated attacker could harvest a real friend's ID from
        // another visible trade and forge a record around it. This mainly stops
        // an opportunistic stranger who can't see that ID at all. Reload every
        // call rather than only when empty — a friends list fetched once and
        // reused for the rest of the session would go stale as a trust boundary
        // the moment the player's real friend list changes; loadGCFriends() is
        // itself a no-op if a load is already in flight.
        await loadGCFriends()
        let trustedSenderIDs = Set(gcFriends.map(\.id))
        let fetched = await CardTradeBackend.fetchIncoming(for: gcLocalPlayerID)
        let existingIDs = Set(pendingIncomingTrades.map(\.id))
        // Exclude already-claimed trades too — their CloudKit record can still
        // read "pending" if markClaimed never confirmed (see claimIncomingTrade).
        // Also reject anything not from a current friend, or naming a cardID that
        // isn't a real registered card — either means the record wasn't written by
        // sendDuplicateCard and is treated as forged rather than a legitimate gift.
        let newTrades = fetched.filter {
            !existingIDs.contains($0.id)
                && !claimedTradeIDs.contains($0.id)
                && trustedSenderIDs.contains($0.fromPlayerID)
                && $0.cardDefinition != nil
        }
        if !newTrades.isEmpty {
            pendingIncomingTrades.append(contentsOf: newTrades)
            persist()
        }
    }

    /// Picks up the `.claimed` transition a recipient wrote via `markClaimed` so the
    /// sender's "Sent" list reflects reality instead of showing "Pending" forever.
    func refreshOutgoingTrades() async {
        guard isCardTradingEnabled, gcIsAuthenticated else { return }
        let fetched = await CardTradeBackend.fetchOutgoing(for: gcLocalPlayerID)
        guard !fetched.isEmpty else { return }
        // Built with a merge closure rather than uniqueKeysWithValues: a duplicate id in
        // `fetched` (e.g. an unexpected CloudKit query result) must not crash the app —
        // keep the first occurrence and move on.
        let remoteByID = Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var changed = false
        for i in pendingOutgoingTrades.indices {
            guard let remote = remoteByID[pendingOutgoingTrades[i].id],
                  remote.status != pendingOutgoingTrades[i].status else { continue }
            pendingOutgoingTrades[i].status = remote.status
            changed = true
        }
        if changed { persist() }
    }

    func loadGCFriends() async {
        // Re-entrancy guard: refreshIncomingTrades's view-appear .task, the
        // manual Refresh button, and FriendPickerSheet's own .task can all
        // call this concurrently — without this, two overlapping GKLocalPlayer
        // friend-list fetches would race to overwrite gcFriends.
        guard isCardTradingEnabled, !gcIsLoadingFriends else { return }
        gcIsLoadingFriends = true
        gcFriends = await loadGameCenterFriends()
        gcIsLoadingFriends = false
    }

    // MARK: Update systems after merge / rescue

    func updateAllAfterMerge(chainID: ChainID, tier: Int) {
        // Recirculation scales with how deep the player has actually got (Phase 2).
        if ContentRegistry.shared.chain(chainID)?.category == .animal {
            let wasDeepest = deepestUnlockedTier
            deepestUnlockedTier = max(deepestUnlockedTier, tier)
            if deepestUnlockedTier > wasDeepest { checkTierUnlock() }
        }
        quests.updateQuestsAfterMerge(chainID: chainID, tier: tier)
        // Memory (Pachyderms .hedgehog): quest progress counts double.
        //
        // Daily tasks are no longer advanced here. Since v40 they are hand-in
        // baskets whose fulfilment is read live off the board
        // (`boardTaskCensus`), so a merge that produces a wanted creature is
        // reflected the instant it lands — there is nothing to increment, and
        // nothing for the doubling to apply to.
        let hedgehogChain = ContentRegistry.animalChainID(.hedgehog)
        if chainID == hedgehogChain && unlockedSuperpowerSpecies.contains(AnimalSpecies.hedgehog.rawValue) {
            quests.updateQuestsAfterMerge(chainID: chainID, tier: tier)
        }
        if let rewards = quests.recordSpotlightMerge(chainID: chainID) {
            kibbleEngine.kibble  += rewards.kibble
            kibbleEngine.dogTags += rewards.dogTags
        }
    }

    func updateAllAfterRescue() {
        quests.updateQuestsAfterRescue()
    }

    /// D6 (Spec_SpendQuotaDailies.md, Task 3.2) — the chokepoint every real
    /// currency-spend site calls into (Task 3.3). No shared spend/deduct
    /// helper exists anywhere in this codebase, so each site still does its
    /// own balance math; this is purely additive on top of that, mirroring
    /// updateAllAfterMerge/Rescue above.
    func updateAllAfterSpend(kind: RewardKind, amount: Int) {
        quests.updateQuestsAfterSpend(kind: kind, amount: amount)
    }

    // MARK: Superpower System

    /// Check whether the just-merged family should unlock its superpower now.
    private func checkSuperpowerUnlock(species: AnimalSpecies, tier: Int) {
        guard tier == Superpower.unlockTier else { return }
        guard !unlockedSuperpowerSpecies.contains(species.rawValue) else { return }
        unlockedSuperpowerSpecies.append(species.rawValue)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        showSuperpowerUnlockBanner = true
        superpowerUnlockBannerSpecies = species
        superpowerBannerGeneration += 1
        let superpowerGeneration = superpowerBannerGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard self.superpowerBannerGeneration == superpowerGeneration else { return }
            self.showSuperpowerUnlockBanner = false
        }
    }

    /// Banner copy for the unlock celebration — actives no longer grant a permanent
    /// button; they become eligible to find their ability as a board piece via the
    /// family's own sub-object completions (see the drop-chance check alongside
    /// rollRarityForCompletedSubObject). Passives are unchanged.
    func superpowerUnlockBannerDetail(for species: AnimalSpecies) -> String {
        let sp = species.superpower
        if sp.isActive {
            return "\(sp.name) pieces may now drop when \(species.spawnerName) sub-objects complete."
        }
        return "\(species.spawnerName): \(sp.name) — \(sp.description)"
    }

    /// Place a free tile at a random empty cell. Returns false if the board is full.
    @discardableResult
    private func placeFreeTile(chainID: ChainID, tier: Int) -> Bool {
        let empty = emptyUnlockedCells
        guard let target = empty.randomElement() else { return false }
        boardState.setItem(BoardItem(chainID: chainID, tier: tier), at: target.position)
        recalcBoardIsFull()
        animatingCell = target.position
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            self.animatingCell = nil
        }
        return true
    }

    /// Fire all passive superpowers that trigger on a successful merge.
    private func applyPassivePowers(mergedSpecies: AnimalSpecies?, mergePos: GridPosition, emptyPos: GridPosition) {
        guard let species = mergedSpecies else { return }
        let unlocked = unlockedSuperpowerSpecies

        // Fetch! (Canines .dog): every 5th merge spawns a free Stage-1 Canine.
        if unlocked.contains(AnimalSpecies.dog.rawValue) && mergeCount % 5 == 0 {
            placeFreeTile(chainID: ContentRegistry.animalChainID(.dog), tier: 0)
        }

        // Multiply (Lagomorphs .rabbit): every 4th Lagomorph merge spawns 2 Stage-1 Lagomorphs.
        if species == .rabbit && unlocked.contains(AnimalSpecies.rabbit.rawValue) {
            lagomorphMergeCount += 1
            if lagomorphMergeCount % 4 == 0 {
                let rabbitChain = ContentRegistry.animalChainID(.rabbit)
                placeFreeTile(chainID: rabbitChain, tier: 0)
                placeFreeTile(chainID: rabbitChain, tier: 0)
            }
        }

        // Antler Drop (Cervids .fox): 25% chance to drop a bonus Stage-2 sub-object.
        if species == .fox && unlocked.contains(AnimalSpecies.fox.rawValue) {
            if Int.random(in: 0..<4) == 0 {
                let subChain = "subobject.\(AnimalSpecies.fox.rawValue)"
                let maxSub = ContentRegistry.shared.chain(subChain)?.maxTier ?? 3
                placeFreeTile(chainID: subChain, tier: min(1, maxSub))
            }
        }

        // Current (Aquatics .fish): adjacent sub-objects slide toward the newly empty cell.
        if unlocked.contains(AnimalSpecies.fish.rawValue) {
            applyAquaticsCurrent(emptyPos: emptyPos)
        }
    }

    /// Slide any adjacent sub-object items into `emptyPos` (first one found wins).
    private func applyAquaticsCurrent(emptyPos: GridPosition) {
        let neighbors = [
            GridPosition(row: emptyPos.row - 1, col: emptyPos.col),
            GridPosition(row: emptyPos.row + 1, col: emptyPos.col),
            GridPosition(row: emptyPos.row,     col: emptyPos.col - 1),
            GridPosition(row: emptyPos.row,     col: emptyPos.col + 1),
        ]
        for neighbor in neighbors {
            guard neighbor.row >= 0, neighbor.row < rows,
                  neighbor.col >= 0, neighbor.col < cols else { continue }
            guard let item = boardState.item(at: neighbor) else { continue }
            guard ContentRegistry.shared.chain(item.chainID)?.category == .subObject else { continue }
            boardState.setItem(item, at: emptyPos)
            boardState.clearItem(at: neighbor)
            return
        }
    }

    // MARK: Active superpower pieces — spent by merging onto an eligible board item
    //
    // No more permanent unlock + cooldown button. Each active family's ability is a
    // single-use `.superpower`-category BoardItem (see ItemChain.makeSuperpowerChain)
    // found via the sub-object drop system, placed/stored like any other item, and
    // spent by dragging it onto an eligible target — see attemptMergeOrMove's
    // `srcItem.chain?.category == .superpower` branch, which calls this dispatcher.

    /// Returns whether the piece was actually spent. `target` is read-only here —
    /// each handler owns whatever mutation the target cell needs (or none).
    private func applySuperpowerMerge(pieceChainID: ChainID, at pos: GridPosition, target: BoardItem) -> Bool {
        guard let species = AnimalSpecies(rawValue: pieceChainID.replacingOccurrences(of: "superpower.", with: "")) else {
            return false
        }
        // Leap is an armed two-step sequence (see applyLeapPiece/handleLeapTap) — any
        // other superpower piece used in between, including a second Leap piece,
        // could change or clear the armed cell without leapSourceCell knowing. Force
        // the in-flight Leap to be completed or explicitly cancelled first.
        guard !leapMode else {
            enqueueToast(Toast(kind: .info("Finish or cancel Leap first."))); return false
        }
        guard target.bubbledAt == nil else {
            enqueueToast(Toast(kind: .info("Can't use that on a bubbled item."))); return false
        }
        switch species {
        case .cat:       return applySplitterPiece(at: pos, target: target)
        case .guineaPig: return applyStampedePiece(at: pos, target: target)
        case .pony:      return applySprintPiece(target: target)
        case .lizard:    return applyLeapPiece(at: pos, target: target)
        case .parrot:    return applyMimicPiece(target: target)
        case .ferret:    return applyPouchPiece(at: pos, target: target)
        default:         return false
        }
    }

    /// Nine Lives ("Splitter", Felines .cat): the target drops one tier, and a second
    /// copy of that same lower tier is placed elsewhere — splitting one merged item
    /// into two of its prior stage.
    private func applySplitterPiece(at pos: GridPosition, target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        guard target.tier > 0 else {
            enqueueToast(Toast(kind: .info("That's already at its first stage."))); return false
        }
        // Confirm there's somewhere for the second copy *before* touching the
        // target — otherwise a full board+inventory would downgrade the target,
        // silently lose the copy, and still report success.
        let hasRoom = !emptyUnlockedCells.isEmpty || inventoryStore.inventory.contains(where: { $0 == nil })
        guard hasRoom else {
            triggerToast(.inventoryFull); return false
        }
        let splitTier = target.tier - 1
        boardState.setItem(BoardItem(chainID: target.chainID, tier: splitTier), at: pos)
        placeOrBankItem(BoardItem(chainID: target.chainID, tier: splitTier))
        return true
    }

    /// Stampede (Ungulates .guineaPig): instantly merges all same-tier pairs of the
    /// target's chain, scoped to that one family instead of the whole board.
    private func applyStampedePiece(at pos: GridPosition, target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        let hasPartner = flatBoard.contains {
            $0.position != pos && $0.item?.chainID == target.chainID
                && $0.item?.tier == target.tier && $0.item?.bubbledAt == nil
        }
        guard hasPartner else {
            enqueueToast(Toast(kind: .info("No matching pair to stampede yet."))); return false
        }
        runStampede(scopedTo: target.chainID)
        return true
    }

    /// Repeatedly merges same-tier pairs of one chain until none remain — same loop
    /// shape the old whole-board Stampede used, just parameterized to one chainID.
    private func runStampede(scopedTo chainID: ChainID) {
        var changed = true
        while changed {
            changed = false
            let positions = flatBoard
                .filter { $0.item?.chainID == chainID && $0.item?.bubbledAt == nil }
                .map(\.position)
            var groups: [Int: [GridPosition]] = [:]
            for p in positions {
                guard let tier = boardState.item(at: p)?.tier else { continue }
                groups[tier, default: []].append(p)
            }
            for (_, tierPositions) in groups where tierPositions.count >= 2 {
                let a = tierPositions[0]; let b = tierPositions[1]
                guard let itemA = boardState.item(at: a) else { continue }
                guard let next = ContentRegistry.shared.nextTier(chainID, after: itemA.tier) else { continue }
                boardState.setItem(BoardItem(chainID: chainID, tier: next), at: b)
                boardState.clearItem(at: a)
                mergeCount += 1
                lastMergeTimestamp = Date().timeIntervalSince1970
                updateAllAfterMerge(chainID: chainID, tier: next)
                let mergedSpecies = AnimalSpecies(rawValue: chainID.replacingOccurrences(of: "animal.", with: ""))
                if let sp = mergedSpecies { checkSuperpowerUnlock(species: sp, tier: next) }
                applyPassivePowers(mergedSpecies: mergedSpecies, mergePos: b, emptyPos: a)
                changed = true
            }
        }
        recalcBoardIsFull()
        SoundManager.shared.playMerge()
    }

    /// Sprint (Equines .pony): starts the 60s kibble-regen-double buff. The only
    /// ability that keeps a timer — that duration is the effect itself, not a reuse
    /// cooldown on the (now consumed, one-shot) piece.
    private func applySprintPiece(target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        equineSprintRemaining = 60.0
        enqueueToast(Toast(kind: .info("Kibble regen doubled for 60 s!")))
        return true
    }

    /// Leap (Amphibians .lizard): arms the target tile for teleport — the player's
    /// next tap on an empty cell moves it there (handleLeapTap).
    private func applyLeapPiece(at pos: GridPosition, target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        leapMode = true
        leapSourceCell = pos
        enqueueToast(Toast(kind: .info("Leap: tap an empty cell for the destination.")))
        return true
    }

    /// Call from the UI when Leap mode is active and the player taps a cell — picks
    /// the destination for the tile applyLeapPiece armed.
    func handleLeapTap(at pos: GridPosition) {
        guard leapMode, let src = leapSourceCell else { return }
        guard boardState.isEmpty(at: pos), boardState.isUnlocked(at: pos) else {
            enqueueToast(Toast(kind: .info("Tap an empty cell for the destination."))); return
        }
        // Re-validate the source wasn't changed by something else while Leap was
        // armed — trust nothing captured back when the piece was first merged.
        guard let srcItem = boardState.item(at: src), srcItem.bubbledAt == nil else {
            leapMode = false; leapSourceCell = nil
            enqueueToast(Toast(kind: .info("That tile is gone — Leap cancelled."))); return
        }
        boardState.setItem(srcItem, at: pos)
        boardState.clearItem(at: src)
        leapMode = false; leapSourceCell = nil
        recalcBoardIsFull()
        SoundManager.shared.playMerge()
    }

    /// Mimic (Primates .parrot): spawns a free Stage-1 tile matching the target's family.
    private func applyMimicPiece(target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        guard placeFreeTile(chainID: target.chainID, tier: 0) else {
            enqueueToast(Toast(kind: .info("Board is full!"))); return false
        }
        return true
    }

    /// Pouch (Marsupials .ferret): banks the target directly into inventory —
    /// permanent, not the old temporary 30s hold (inventory already covers that).
    private func applyPouchPiece(at pos: GridPosition, target: BoardItem) -> Bool {
        guard target.chain?.category == .animal else {
            enqueueToast(Toast(kind: .info("Not a valid target for that."))); return false
        }
        guard inventoryStore.addItem(target) else {
            enqueueToast(Toast(kind: .info("Inventory is full!"))); return false
        }
        boardState.clearItem(at: pos)
        return true
    }

    /// Applies the daily-challenge sweep bundle. All three call sites reach
    /// `checkAllDailyChallengesComplete` through here, and that function is the
    /// only producer of a `QuestRewards`, so this is the single chokepoint for
    /// the sweep — which is why the Care Points award sits here rather than
    /// being repeated at each caller.
    private func applyQuestRewards(_ r: QuestRewards) {
        kibbleEngine.kibble  += withPassBonus(r.kibble)
        kibbleEngine.dogTags += r.dogTags
        grantXP(r.xp)
        earnCoins(r.coins)
        awardCarePoints(carePointsPerDailySweep)
        if r.showBonus, !r.bannerText.isEmpty {
            SoundManager.shared.playDailyChallenge()
            HapticManager.shared.successPattern()
            enqueueToast(Toast(kind: .info(r.bannerText)))
        }
    }

    // MARK: Quest logic

    func generateQuest() -> Quest {
        quests.generateQuest(unlockedChainIDs: progression.unlockedChainIDs,
                             playerLevel: playerLevel)
    }

    func setupQuestsPublic() { setupQuests() }

    func claimQuest(id: UUID) {
        guard let quest = quests.claimAndReplace(questID: id,
                                                 unlockedChainIDs: progression.unlockedChainIDs,
                                                 playerLevel: playerLevel)
        else { return }
        kibbleEngine.kibble  += withPassBonus(quest.kibbleReward)
        kibbleEngine.dogTags += quest.dogTagReward + cachedActiveBonuses.questDogTagBonus
        grantXP(quest.difficulty.xpReward)

        var coinEarned = quest.difficulty.coinReward
        if quest.difficulty == .legendary { coinEarned += cachedActiveBonuses.legendaryQuestCoinBonus }
        earnCoins(coinEarned)
        awardCarePoints(carePoints(forQuest: quest.difficulty))
        playtestMetrics.recordQuestClaim(quest.difficulty)
        closeCoachMark(.firstQuestClaim)

        // Rescue-tier producers replaced by family spawners (earned via map).
        // Award bonus Dog Tags instead for hard/legendary quests.
        switch quest.difficulty {
        case .hard      where Int.random(in: 1...4) == 1: kibbleEngine.dogTags += 3
        case .legendary where Int.random(in: 1...2) == 1: kibbleEngine.dogTags += 5
        default: break
        }
        switch quest.difficulty {
        case .easy      where Int.random(in: 1...4) == 1: placeToolbox()
        case .medium:    placeToolbox()
        case .hard:      placeToolbox(); placeToolbox()
        case .legendary: placeToolbox(); placeToolbox(); placeToolbox()
        default: break
        }
        persist()
    }

    private func placeToolbox() {
        let lot = buildToolboxLot()
        playtestMetrics.recordToolboxPlaced()
        let empty = emptyUnlockedCells
        if let target = empty.randomElement() {
            pendingMaterialLots.append(lot)
            boardState.setItem(BoardItem(chainID: ContentRegistry.toolboxChainID, tier: 0), at: target.position)
            recalcBoardIsFull()
        } else {
            // Board full — absorb materials immediately; no tile placed.
            playtestMetrics.recordMaterialUnits(PlaytestMetrics.materialUnits(in: lot))
            inventoryStore.absorbMaterialItems(lot)
            enqueueToast(Toast(kind: .info("Materials collected! (\(lot.count) items)")))
        }
    }

    /// Tap a toolbox tile to instantly absorb all materials from its lot into
    /// the accumulator. The base tier (quest-awarded) draws from the queued
    /// lot rolled when it was placed; a merged, higher tier (Gap_Analysis_Round2
    /// 3.3) has no queued lot of its own, so its (richer) contents are rolled
    /// fresh here instead -- opening it now is the "small payout" side of the
    /// merge-or-open decision, but even that is bigger than the base tier's.
    func absorbToolbox(at pos: GridPosition) {
        guard let item = boardState.item(at: pos),
              item.chainID == ContentRegistry.toolboxChainID else { return }
        let lot = item.tier == 0
            ? (pendingMaterialLots.isEmpty ? [] : pendingMaterialLots.removeFirst())
            : buildToolboxLot(chestTier: item.tier)
        playtestMetrics.recordMaterialUnits(PlaytestMetrics.materialUnits(in: lot))
        inventoryStore.absorbMaterialItems(lot)
        boardState.clearItem(at: pos)
        selectedCell = nil
        closeCoachMark(.toolbox)   // the tap the tip teaches
        if !lot.isEmpty {
            let woodCount   = lot.filter { $0.chainID == ContentRegistry.woodChainID }.count
            let metalCount  = lot.filter { $0.chainID == ContentRegistry.metalChainID }.count
            let cementCount = lot.filter { $0.chainID == ContentRegistry.cementChainID }.count
            var parts: [String] = []
            if woodCount   > 0 { parts.append("Wood ×\(woodCount)") }
            if metalCount  > 0 { parts.append("Metal ×\(metalCount)") }
            if cementCount > 0 { parts.append("Cement ×\(cementCount)") }
            let name = item.def?.name ?? "Toolbox"
            enqueueToast(Toast(kind: .info("\(name) collected! \(parts.joined(separator: ", "))")))
        }
        SoundManager.shared.playButtonTap()
        recalcBoardIsFull()
        persist()
    }

    /// Tap a currency-chain tile (Phase 4, Task 4.1) to instantly collect its
    /// kibble/coin value and remove it. Merging (drag) is still how the player
    /// reaches a richer tier first — tapping is the "collect now" half of the
    /// tradeoff. Returns `false` (no-op) for anything that isn't a currency item,
    /// so callers can chain it into their own tap-dispatch without a separate guard.
    /// Also `false` for a locked cache (Task 4.2) — visible, but not yet collectible.
    @discardableResult
    func collectCurrencyItem(at pos: GridPosition) -> Bool {
        guard boardState.isUnlocked(at: pos),
              let item = boardState.item(at: pos),
              ContentRegistry.shared.chain(item.chainID)?.category == .currency else { return false }
        boardState.clearItem(at: pos)
        if selectedCell == pos { selectedCell = nil }
        let message: String
        switch item.chainID {
        case ContentRegistry.kibbleCurrencyChainID:
            let amount = kibbleCurrencyValue(tier: item.tier)
            kibbleEngine.kibble += amount
            message = "+\(amount) Kibble"
        case ContentRegistry.coinCurrencyChainID:
            let amount = coinCurrencyValue(tier: item.tier)
            earnCoins(amount)
            message = "+\(amount) Coins"
        default:
            message = ""
        }
        if !message.isEmpty { enqueueToast(Toast(kind: .info(message))) }
        SoundManager.shared.playButtonTap()
        recalcBoardIsFull()
        persist()
        return true
    }

    /// Coins a completed sub-object (a sub-object chain's top tier) pays when
    /// collected, or `nil` if `item` is anything else. Single source for both the
    /// collect and the drag hint, so the number shown is the number paid.
    private func completedSubObjectPayout(_ item: BoardItem) -> Int? {
        guard let chain = ContentRegistry.shared.chain(item.chainID),
              chain.category == .subObject,
              item.tier == chain.maxTier else { return nil }
        return (item.rarity ?? .speed).coinValue
    }

    /// Tap a completed sub-object (a sub-object chain's top tier, e.g. the
    /// Canines "Golden Ball") left on the board to cash it in for coins. Without
    /// this, a completed tile that was never routed to storage (storage full, or
    /// placed back on the board) had no exit. Pays the rolled rarity's coin value,
    /// falling back to the `.speed` value for a tile that never rolled one.
    /// Returns `false` (no-op) for anything else, including lower-tier sub-objects,
    /// top-tier animals, and tiles in a locked cell.
    @discardableResult
    func collectCompletedSubObject(at pos: GridPosition) -> Bool {
        guard boardState.isUnlocked(at: pos),
              let item = boardState.item(at: pos),
              let amount = completedSubObjectPayout(item) else { return false }
        boardState.clearItem(at: pos)
        if selectedCell == pos { selectedCell = nil }
        earnCoins(amount)
        enqueueToast(Toast(kind: .info("+\(amount) Coins")))
        SoundManager.shared.playButtonTap()
        recalcBoardIsFull()
        persist()
        return true
    }

    /// `chestTier` is the toolbox chain tier being opened (0 = base, quest-awarded;
    /// 1-2 only reachable by merging) -- it richens both how many items land and
    /// how good a roll they get, so a merged chest is a strictly better payout
    /// than opening the two base ones it was built from separately (Gap_Analysis_Round2 3.3).
    private func buildToolboxLot(chestTier: Int = 0) -> [BoardItem] {
        let materialChainIDs = [ContentRegistry.woodChainID,
                                ContentRegistry.metalChainID,
                                ContentRegistry.cementChainID]
        let maxTier = min(5, toolboxMaxTier(forPlayerLevel: progression.playerLevel) + chestTier)
        var items: [BoardItem] = []
        for chainID in materialChainIDs {
            let count = Int.random(in: 1...3) + chestTier
            for _ in 0..<count {
                items.append(BoardItem(chainID: chainID, tier: weightedToolboxTier(max: maxTier)))
            }
        }
        return items
    }

    private var boardToolboxCount: Int {
        flatBoard.filter { $0.item?.chainID == ContentRegistry.toolboxChainID }.count
    }

    private func weightedToolboxTier(max maxTier: Int) -> Int {
        let weights = (0...maxTier).map { maxTier + 1 - $0 }
        let total   = weights.reduce(0, +)
        var roll    = Int.random(in: 0..<total)
        for (tier, weight) in zip(0...maxTier, weights) {
            if roll < weight { return tier }
            roll -= weight
        }
        return 0
    }

    // MARK: Daily challenges wrappers

    func checkDailyChallengeReset() {
        quests.checkDailyChallengeReset(
            unlockedAnimalChainIDs: progression.unlockedAnimalChainIDs,
            playerLevel: playerLevel)
    }

    func generateDailyChallenges() {
        quests.generateDailyChallenges(
            unlockedAnimalChainIDs: progression.unlockedAnimalChainIDs,
            playerLevel: playerLevel)
    }

    /// Surrenders the creatures a daily task asks for and pays its coins
    /// (`Spec_DailyHandInTasks.md` §6). The stock check re-runs against the
    /// live census inside `claimDailyTask`, so a card left on screen while the
    /// board changed underneath it cannot be claimed on stale state.
    func claimDailyTask(id: UUID) {
        guard let task = quests.claimDailyTask(id: id, census: boardTaskCensus) else {
            enqueueToast(Toast(kind: .info("Not everything is on the board yet.")))
            return
        }
        surrenderBoardItems(Dictionary(task.lines.map { ($0.key, $0.count) },
                                       uniquingKeysWith: +))
        closeCoachMark(.firstDailyHandIn)   // the claim the tip teaches
        earnCoins(task.coinReward)
        grantXP(task.difficulty.xpReward)
        awardCarePoints(carePoints(forQuest: task.difficulty))
        recalcBoardIsFull()
        playtestMetrics.recordDailyTaskClaim(
            sweptAll: quests.dailyChallenges.allSatisfy(\.isClaimed))
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        enqueueToast(Toast(kind: .info("Task complete! +\(task.coinReward) Coins")))
        if let rewards = quests.checkAllDailyChallengesComplete(
            coinsPerDailyComplete: cachedActiveBonuses.coinsPerDailyComplete) {
            applyQuestRewards(rewards)
        }
        persist()
    }

    /// Clears exactly the wanted number of each chain/tier from the board, in
    /// row-major scan order (top row first, left to right), skipping bubbled
    /// items for the same reason `boardTaskCensus` does not count them. The ONE
    /// removal helper for daily hand-in tasks and adoption-order delivery
    /// (`Spec_HeldItemOrders.md` §3.2), so the scan order cannot drift between
    /// them. Mirrors `claimAmbassadorQuest()`, this codebase's existing
    /// precedent for surrendering board pieces.
    ///
    /// Does not recalc the board: the caller does, after it has finished.
    /// Returns what it removed and from where, for the order-delivery
    /// departure animation.
    @discardableResult
    private func surrenderBoardItems(_ wanted: [ChainTierKey: Int]) -> [DepartingItem] {
        var removed: [DepartingItem] = []
        var remaining = wanted.filter { $0.value > 0 }
        guard !remaining.isEmpty else { return removed }
        outer: for r in 0..<rows {
            for c in 0..<cols {
                let pos = GridPosition(row: r, col: c)
                guard boardState.isUnlocked(at: pos),
                      let item = boardState.item(at: pos), item.bubbledAt == nil else { continue }
                let key = ChainTierKey(chainID: item.chainID, tier: item.tier)
                guard let left = remaining[key] else { continue }
                boardState.clearItem(at: pos)
                removed.append(DepartingItem(position: pos, item: item))
                if left <= 1 { remaining[key] = nil } else { remaining[key] = left - 1 }
                if remaining.isEmpty { break outer }
            }
        }
        return removed
    }

    /// An item a delivery has just taken off the board, still drawn fading and
    /// shrinking out of its cell for `orderDepartureDuration`. Session-only,
    /// never persisted; the item is already gone from board state.
    struct DepartingItem: Identifiable, Equatable {
        let id = UUID()
        let position: GridPosition
        let item: BoardItem
    }

    /// Items currently leaving the board after an order delivery (task 1.5).
    var departingItems: [DepartingItem] = []

    func updateQuestsAfterMerge(chainID: ChainID, tier: Int) {
        quests.updateQuestsAfterMerge(chainID: chainID, tier: tier)
    }

    // MARK: Daily login

    /// Registers today's visit and, on a new day, **pays the reward on the spot**
    /// (specs/Spec_LoginGrantAtCheck.md). It used to wait for a Claim tap, but the
    /// visit date is saved by the next ordinary save while the reward was only
    /// paid on the tap -- so quitting between the two lost the day's reward for
    /// good. Paying here puts the date and the balance in the same save: they
    /// either both persist or neither does, and a next launch pays once.
    func checkDailyLogin() {
        let isNew = quests.checkDailyLogin()
        loginStreakDay = quests.loginStreakDay
        if isNew { grantLoginReward() }
        showLoginReward = isNew
    }

    /// Pays the day reward and any Total Days milestone bonus. Called once per
    /// new day, from `checkDailyLogin` only.
    private func grantLoginReward() {
        let idx    = max(0, min(loginStreakDay - 1, loginDailyRewards.count - 1))
        let reward = loginDailyRewards[idx]
        kibbleEngine.kibble  += reward.kibble
        kibbleEngine.dogTags += reward.dogTags
        if let milestone = loginMilestoneToday {
            kibbleEngine.kibble  += milestone.kibble
            kibbleEngine.dogTags += milestone.dogTags
            if let pack = milestone.cardPack { earnCardPack(pack) }
        }
    }

    /// Closes the Good Morning popup. The reward was already paid by
    /// `checkDailyLogin`; this only dismisses the celebration.
    func dismissLoginReward() {
        showLoginReward = false
    }

    // MARK: Adoption Order Board

    // D14 (Spec_HeldItemOrders.md): an order is filled by items HELD on the board,
    // not by a merge or a spawn producing them. Nothing credits an order as a side
    // effect any more; readiness is derived from `boardTaskCensus` on demand, and
    // an order pays only when it is delivered (`deliverOrder(at:)`).

    /// What the board holds against the persistent order at `index`.
    func orderHeldState(at index: Int) -> OrderHeldState? {
        guard adoptionBoardCoordinator.adoptionOrders.indices.contains(index) else { return nil }
        return adoptionBoardCoordinator.adoptionOrders[index].heldState(census: boardTaskCensus)
    }

    /// What the board holds against the urgent order, if one is live.
    var urgentOrderHeldState: OrderHeldState? {
        adoptionBoardCoordinator.urgentOrder?.heldState(census: boardTaskCensus)
    }

    /// Delivers the persistent order at `index`: takes the wanted items off the
    /// board and pays it. Returns `false`, changing nothing, unless every item is
    /// held right now. The readiness check runs against the LIVE census here, so
    /// a card left on screen while the board changed underneath it (or while
    /// another card took a shared copy) cannot be delivered on stale state.
    @discardableResult
    func deliverOrder(at index: Int) -> Bool {
        guard adoptionBoardCoordinator.adoptionOrders.indices.contains(index) else { return false }
        let order = adoptionBoardCoordinator.adoptionOrders[index]
        guard !order.isClaimed, order.isReady(census: boardTaskCensus) else { return false }
        completeDelivery(of: order)
        noteOrderDelivered(order)
        adoptionBoardCoordinator.markClaimed(at: index)
        // Persistent slots have no timer, so delivering one doesn't touch the
        // rescue-expiring notification: that's the urgent order's job.
        // Weak: a view model that has gone away must not be kept alive for the
        // pause only to regenerate an order nobody will see.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self else { return }
            self.adoptionBoardCoordinator.replaceOrder(
                at: index,
                unlockedChainIDs: self.progression.unlockedAnimalChainIDs,
                playerLevel: self.progression.playerLevel
            )
        }
        persist()
        return true
    }

    /// Delivers the persistent order with this id: what the card's Deliver button
    /// calls, so a card never acts on a stale index. Same rule as
    /// `deliverOrder(at:)`; `false` and no change if it is not open and ready.
    @discardableResult
    func deliverOrder(id: UUID) -> Bool {
        guard let index = adoptionBoardCoordinator.adoptionOrders.firstIndex(where: { $0.id == id })
        else { return false }
        return deliverOrder(at: index)
    }

    /// Whether the urgent order can still be delivered: live, undelivered, and
    /// its clock not yet run out. Its card only reads as ready while this holds.
    var isUrgentOrderDeliverable: Bool {
        guard let order = adoptionBoardCoordinator.urgentOrder else { return false }
        return !order.isClaimed && adoptionBoardCoordinator.urgentOrderTimeRemaining > 0
    }

    /// Delivers the urgent order (Task 5.2): same rule as `deliverOrder(at:)`,
    /// one slot and no index. Its timer keeps running until this succeeds, so an
    /// urgent order that is held but never delivered still expires. Marks it
    /// claimed (reusing `AdoptionOrder.isClaimed`, so the card renders the same
    /// "Adopted!" state), then respawns a fresh one after the same 2-second pause
    /// the persistent slots use.
    @discardableResult
    func deliverUrgentOrder() -> Bool {
        guard var order = adoptionBoardCoordinator.urgentOrder,
              !order.isClaimed, adoptionBoardCoordinator.urgentOrderTimeRemaining > 0,
              order.isReady(census: boardTaskCensus) else { return false }
        completeDelivery(of: order)
        noteOrderDelivered(order)
        order.markDelivered()
        adoptionBoardCoordinator.urgentOrder = order
        NotificationManager.shared.cancelRescueExpiring()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self else { return }
            self.adoptionBoardCoordinator.urgentOrder = nil
            self.adoptionBoardCoordinator.ensureUrgentOrder(
                unlockedChainIDs: self.progression.unlockedAnimalChainIDs,
                playerLevel: self.progression.playerLevel
            )
            self.rescheduleRescueExpiring()
        }
        persist()
        return true
    }

    /// The shared half of both deliveries, run only after readiness was checked:
    /// removes exactly the wanted items (the one removal helper daily tasks use),
    /// frees their cells before the payout so a `.boardItem` reward can land in
    /// one, then pays through the unchanged order payout path.
    private func completeDelivery(of order: AdoptionOrder) {
        let departed = surrenderBoardItems(order.wantedCounts)
        if !departed.isEmpty {
            departingItems.append(contentsOf: departed)
            let ids = Set(departed.map(\.id))
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(orderDepartureDuration + 0.05))
                self.departingItems.removeAll { ids.contains($0.id) }
            }
        }
        recalcBoardIsFull()
        // Kibble is intentionally NOT an order reward (regen timer, dog tags,
        // quests, IAP only).
        SoundManager.shared.playRescueClaim()
        grantXP(xpPerOrderFulfil)
        applyRewards(order.rewards)
        emitRewardBurst(for: order)
        feedParallelBoardEnergy()
        awardCarePoints(carePointsPerOrder)
        awardSmilePoints(order.smileValue)
    }

    /// Applies a reward list to player state. Shared by `deliverOrder(at:)`,
    /// `deliverUrgentOrder()`, and the milestone-track claim path (Phase 6b) —
    /// previously duplicated verbatim between the first two (see QA-04 in
    /// docs/CODE_HEALTH.md for why that duplication pattern is worth avoiding
    /// from the start rather than fixing later).
    ///
    /// **Trap for a future caller:** `.coins` always adds
    /// `cachedActiveBonuses.coinsPerOrderFulfil` — correct for the two order
    /// paths this was extracted from, wrong for any future non-order caller
    /// (e.g. a Pass event) that pays raw coins. No current caller hits this —
    /// the milestone track only pays kibble/dog tags (Spec_Phase6b_MilestoneTrack.md
    /// §4) — but it's not validated against, so flag it here rather than let
    /// it surprise whoever adds the next one.
    private func applyRewards(_ rewards: [OrderReward]) {
        for reward in rewards {
            switch reward.kind {
            case .dogTags:  kibbleEngine.dogTags += reward.amount
            case .coins:    earnCoins(reward.amount + cachedActiveBonuses.coinsPerOrderFulfil)
            case .kibble:   kibbleEngine.kibble += reward.amount
            case .xp:       grantXP(reward.amount)
            case .cardPack:
                if let raw = reward.payloadID, let pack = CardPackType(rawValue: raw) { earnCardPack(pack) }
            case .boardItem:
                // Recirculation (Task 2.3a) — place the paid-out item on the board,
                // or bank it to inventory when there's no free cell.
                guard let chainID = reward.payloadID else { break }
                let maxTier = ContentRegistry.shared.chain(chainID)?.maxTier ?? 0
                let item = BoardItem(chainID: chainID,
                                     tier: min(max(0, reward.payloadTier ?? 0), maxTier))
                for _ in 0..<max(1, reward.amount) { placeOrBankItem(item) }
            case .material:
                // Task 5.3 — feed the hard slot's material reward into the same
                // accumulator Toolboxes use (with its 2:1 cascade), rather than
                // a separate mechanic.
                guard let chainID = reward.payloadID else { break }
                let item = BoardItem(chainID: chainID, tier: max(0, reward.payloadTier ?? 0))
                inventoryStore.absorbMaterialItems(Array(repeating: item, count: max(1, reward.amount)))
            case .eventToken:
                // Phase 6b — the milestone track's faucet. payloadID is the
                // event/track ID (Spec_Phase6b_MilestoneTrack.md §3.3).
                guard let eventID = reward.payloadID else { break }
                progressTrack.advance(trackID: eventID, by: reward.amount)
            }
        }
    }

    /// Order payouts in flight to the HUD (specs/Spec_RewardFlight.md). Purely
    /// presentational: the rewards were already applied when this is appended.
    var rewardBursts: [RewardBurst] = []

    /// Records an order's payout for the flight overlay, then drops it once the
    /// longest sprite has landed.
    private func emitRewardBurst(for order: AdoptionOrder) {
        var items: [RewardBurstItem] = []
        for reward in order.rewards {
            switch reward.kind {
            case .coins:
                let amount = reward.amount + cachedActiveBonuses.coinsPerOrderFulfil
                if amount > 0 { items.append(RewardBurstItem(kind: .coins, amount: amount)) }
            case .dogTags:
                if reward.amount > 0 { items.append(RewardBurstItem(kind: .dogTags, amount: reward.amount)) }
            default: break
            }
        }
        items.append(RewardBurstItem(kind: .xp, amount: xpPerOrderFulfil))
        let burst = RewardBurst(sourceID: order.id, items: items)
        rewardBursts.append(burst)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            self.rewardBursts.removeAll { $0.id == burst.id }
        }
    }

    /// A claimed order feeds the live Parallel Board event's energy
    /// (specs/Spec_ParallelOrderEnergy.md). No event live means no coordinator,
    /// so this does nothing outside one.
    private func feedParallelBoardEnergy() {
        activeParallelBoardEvent?.energy.addBonus(parallelBoardEnergyPerOrder)
    }

    /// Schedules (or cancels) the rescue-expiring notification against the
    /// urgent order — the only order left with a real countdown (Task 5.2).
    private func rescheduleRescueExpiring() {
        guard let order = adoptionBoardCoordinator.urgentOrder, !order.isComplete,
              adoptionBoardCoordinator.urgentOrderTimeRemaining > 120 else {
            NotificationManager.shared.cancelRescueExpiring()
            return
        }
        let expiresAt = Date().addingTimeInterval(adoptionBoardCoordinator.urgentOrderTimeRemaining)
        NotificationManager.shared.scheduleRescueExpiring(expiresAt: expiresAt)
    }

    // Persistent slots have no timer, so skipping one doesn't touch the
    // rescue-expiring notification — that's the urgent order's job now.
    func skipOrder(at index: Int) {
        guard adoptionBoardCoordinator.canSkip(at: index,
                                               kibbleCost: adoptionSkipCost,
                                               currentKibble: kibbleEngine.kibble) else { return }
        kibbleEngine.kibble -= adoptionSkipCost
        updateAllAfterSpend(kind: .kibble, amount: adoptionSkipCost)
        adoptionBoardCoordinator.skipOrder(at: index,
                                           unlockedChainIDs: progression.unlockedAnimalChainIDs,
                                           playerLevel: progression.playerLevel)
        persist()
    }

    // MARK: Weekly spotlight

    func updateWeeklySpotlight() {
        quests.updateWeeklySpotlight(unlockedChainIDs: progression.unlockedChainIDs)
    }

    func recordSpotlightMerge(chainID: ChainID) {
        if let rewards = quests.recordSpotlightMerge(chainID: chainID) {
            kibbleEngine.kibble  += rewards.kibble
            kibbleEngine.dogTags += rewards.dogTags
        }
    }

    // MARK: Spawn multiplier

    func cycleSpawnMultiplier() {
        progression.cycleSpawnMultiplier()
        persist()
    }

    // MARK: Invite

    func recordInviteSent() {
        inviteProgress.invitesSent += 1
        persist()
    }

    func claimInviteMilestone(tier: Int) {
        guard let milestone = inviteMilestones.first(where: { $0.id == tier }),
              inviteProgress.canClaim(milestone) else { return }
        inviteProgress.claimedMilestones.append(tier)
        let kibble = withPassBonus(milestone.kibbleReward)
        // Uncapped, like every other reward-granting path — see ShopView.swift's own
        // documented invariant: "quest rewards can exceed the cap." Clamping here
        // silently discarded the reward whenever the player was near/at the cap.
        if kibble > 0 { kibbleEngine.kibble += kibble }
        if milestone.dogTagsReward > 0 { kibbleEngine.dogTags += milestone.dogTagsReward }
        persist()
    }

    // MARK: Sanctuary Pass

    func claimPassDaily() {
        guard canClaimPassDaily else { return }
        passLastClaimDate = Date()
        kibbleEngine.kibble += passDailyKibble
        enqueueToast(Toast(kind: .info("Sanctuary Pass: +\(passDailyKibble) Kibble")))
        persist()
    }

    // MARK: Loyalty Club

    func claimLoyaltyClub() {
        guard canClaimLoyaltyClub else { return }
        let reward = currentLoyaltyReward
        loyaltyClubLastClaimDate = Date()
        loyaltyClubStreak += 1
        loyaltyClubDayIndex = (loyaltyClubDayIndex + 1) % loyaltyClubCycle.count
        kibbleEngine.kibble  += withPassBonus(reward.kibble)
        kibbleEngine.dogTags += reward.dogTags
        if let pack = reward.cardPack { earnCardPack(pack) }
        var text = "Loyalty Club: +\(withPassBonus(reward.kibble)) Kibble"
        if reward.dogTags > 0   { text += "  +\(reward.dogTags) Tags" }
        if reward.cardPack != nil { text += "  + Card Pack" }
        enqueueToast(Toast(kind: .info(text)))
        persist()
    }

    // MARK: Rewarded ads

    func watchRewardedAd(provider: RewardedAdProvider = StubAdProvider()) {
        let amount = effectiveAdKibble
        kibbleEngine.watchRewardedAd(provider: provider) { [weak self] in
            self?.kibbleEngine.kibble += amount
        }
    }

    // MARK: Trophy pages (specs/Spec_GoldenBallTrophyPage.md)

    /// Slots filled per family, keyed by AnimalSpecies.rawValue. Persisted.
    var trophyCounts: [String: Int] = [:]

    /// The family a completed sub-object in `item` belongs to, or nil when it
    /// is not a completed sub-object (no rolled effect, or not a sub-object chain).
    private func trophyFamily(of item: BoardItem) -> AnimalSpecies? {
        guard item.rarity != nil,
              item.chainID.hasPrefix("subobject.") else { return nil }
        return AnimalSpecies(rawValue: item.chainID.replacingOccurrences(of: "subobject.", with: ""))
    }

    func trophySlotsFilled(for species: AnimalSpecies) -> Int {
        min(trophyCounts[species.rawValue] ?? 0, trophySlotsPerFamily)
    }

    /// Family of the selected Supplies item when it can still go on a Trophy
    /// page, for the Supplies tab to show its button. nil when it cannot.
    var selectedPowerUpTrophyFamily: AnimalSpecies? {
        guard let slot = selectedPowerUpSlot,
              let item = inventoryStore.powerUpInventory[slot],
              let species = trophyFamily(of: item),
              trophySlotsFilled(for: species) < trophySlotsPerFamily else { return nil }
        return species
    }

    /// Coins the next trophy slot would pay for `species`, including the page
    /// bonus when it is the last slot. For the button label.
    func nextTrophyPayout(for species: AnimalSpecies) -> Int {
        trophySlotCoins + (trophySlotsFilled(for: species) + 1 == trophySlotsPerFamily ? trophyPageBonusCoins : 0)
    }

    /// Fills `species`' next free Trophy slot and pays for it. The caller has
    /// already checked the page has room and removed the ball.
    private func fillNextTrophySlot(for species: AnimalSpecies) -> (payout: Int, filled: Int) {
        let payout = nextTrophyPayout(for: species)
        let filled = trophySlotsFilled(for: species) + 1
        trophyCounts[species.rawValue] = filled
        earnCoins(payout)
        return (payout, filled)
    }

    /// Load-time cleanup for saves from before a completed ball was barred from
    /// animal storage. Cashes every completed sub-object left there, in slot
    /// order: each fills its family's next free Trophy slot, or pays its rarity's
    /// coin value once that family's page is full. Animals, superpower pieces and
    /// tier 0-2 sub-objects stay. Returns the coins paid; 0 means nothing found,
    /// and nothing is toasted or saved. Can be deleted once old saves are clean.
    @discardableResult
    func sweepStoredGoldenBalls() -> Int {
        var swept = 0
        var paid = 0
        for index in inventoryStore.inventory.indices {
            guard let item = inventoryStore.inventory[index],
                  let rarity = item.rarity,
                  item.chainID.hasPrefix("subobject.") else { continue }
            inventoryStore.inventory[index] = nil
            if let species = trophyFamily(of: item), trophySlotsFilled(for: species) < trophySlotsPerFamily {
                paid += fillNextTrophySlot(for: species).payout
            } else {
                earnCoins(rarity.coinValue)
                paid += rarity.coinValue
            }
            swept += 1
        }
        guard swept > 0 else { return 0 }
        inventoryStore.recalcInventoryOccupied()
        enqueueToast(Toast(kind: .info(
            "Cashed \(swept) stored Golden Ball\(swept == 1 ? "" : "s"): +\(paid) coins")))
        persist()
        return paid
    }

    /// Moves the selected completed sub-object onto its family's Trophy page.
    /// Returns true when a slot was filled; leaves the item alone otherwise.
    @discardableResult
    func addSelectedPowerUpToTrophy() -> Bool {
        guard let slot = selectedPowerUpSlot,
              let species = selectedPowerUpTrophyFamily else { return false }
        inventoryStore.powerUpInventory[slot] = nil
        selectedPowerUpSlot = nil
        let (payout, filled) = fillNextTrophySlot(for: species)
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        if filled == trophySlotsPerFamily {
            enqueueToast(Toast(kind: .info("\(species.name) page complete! +\(payout) Coins")))
        } else {
            enqueueToast(Toast(kind: .info("Trophy \(filled)/\(trophySlotsPerFamily) · \(species.name) · +\(payout) Coins")))
        }
        return true
    }

    // MARK: Board themes (specs/Spec_BoardThemes.md)

    /// The player's board look. Free, and changeable at any time.
    var boardTheme: BoardTheme = .meadow
    /// Whether the one-time "Make it yours" sheet has been offered.
    var boardThemePrompted: Bool = false

    /// Built Sanctuary areas, the currency-free key to the two later themes.
    var builtAreaCount: Int { completedAreaIDs.count }

    func isBoardThemeUnlocked(_ theme: BoardTheme) -> Bool {
        theme.isUnlocked(builtAreas: builtAreaCount)
    }

    /// Switches the board look. Refuses (and changes nothing) for a theme the
    /// player has not yet unlocked.
    @discardableResult
    func selectBoardTheme(_ theme: BoardTheme) -> Bool {
        guard isBoardThemeUnlocked(theme) else { return false }
        boardTheme = theme
        persist()
        return true
    }

    /// Records that the first-choice sheet was shown, so it never returns by
    /// itself.
    func markBoardThemePrompted() {
        guard !boardThemePrompted else { return }
        boardThemePrompted = true
        persist()
    }

    // MARK: Sanctuary map

    func isAreaAvailable(_ area: SanctuaryArea) -> Bool {
        guard !completedAreaIDs.contains(area.id) else { return false }
        guard area.requiresPrevious else { return true }
        guard let idx = sanctuaryAreas.firstIndex(where: { $0.id == area.id }), idx > 0 else {
            return false
        }
        let prev = sanctuaryAreas[idx - 1]
        guard completedAreaIDs.contains(prev.id) else { return false }
        return (areaUpgradeLevels[prev.id] ?? 0) >= prev.upgrades.count
    }

    func isAreaPreviousBuilt(_ area: SanctuaryArea) -> Bool {
        guard area.requiresPrevious else { return true }
        guard let idx = sanctuaryAreas.firstIndex(where: { $0.id == area.id }), idx > 0 else { return false }
        return completedAreaIDs.contains(sanctuaryAreas[idx - 1].id)
    }

    func isPreviousFullyUpgraded(_ area: SanctuaryArea) -> Bool {
        guard area.requiresPrevious else { return true }
        guard let idx = sanctuaryAreas.firstIndex(where: { $0.id == area.id }), idx > 0 else { return false }
        let prev = sanctuaryAreas[idx - 1]
        return (areaUpgradeLevels[prev.id] ?? 0) >= prev.upgrades.count
    }

    func canAffordArea(_ area: SanctuaryArea) -> Bool {
        area.costs.allSatisfy { cost in
            inventoryStore.countMaterial(chainID: cost.chainID, tier: cost.tier) >= cost.count
        }
    }

    func buildArea(_ area: SanctuaryArea) {
        guard isAreaAvailable(area), canAffordArea(area) else { return }
        for cost in area.costs {
            for _ in 0..<cost.count {
                inventoryStore.consumeFromToolInventory(chainID: cost.chainID, tier: cost.tier)
            }
        }
        completedAreaIDs.append(area.id)
        let r = area.reward
        if let species = r.newFamilySpawner {
            // Unlock the family's animal chain
            let chainID = ContentRegistry.animalChainID(species)
            if !progression.unlockedChainIDs.contains(chainID) { progression.unlockedChainIDs.append(chainID) }
            // Auto-place the spawner; overflow to storage if board is full
            let spawnerTile = ProducerTile(level: .familySpawner, species: species)
            let emptyUnlocked = emptyUnlockedCells
            if let target = emptyUnlocked.randomElement() {
                boardState.setProducer(spawnerTile, at: target.position)
                recalcBoardIsFull()
                animatingCell = target.position
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    self.animatingCell = nil
                }
            } else {
                // Board full — store in overflow so player can retrieve from inventory
                inventoryStore.overflowProducerStorage.append(spawnerTile)
            }
        }
        if r.bonusKibble  > 0 { kibbleEngine.kibble  += r.bonusKibble }
        if r.bonusDogTags > 0 { kibbleEngine.dogTags += r.bonusDogTags }
        if r.bonusXP      > 0 { grantXP(r.bonusXP) }
        if cachedActiveBonuses.areaEventCoins > 0 { earnCoins(cachedActiveBonuses.areaEventCoins) }
        presentAreaBuiltBanner(title: "\(area.displayName) Built!", detail: r.primaryMessage())
        persist()
    }

    /// Shows the area-built/upgraded banner and schedules its auto-dismiss. Shared by both
    /// the build and upgrade call sites (previously duplicated verbatim); the generation
    /// guard prevents a build-then-immediate-upgrade from having its banner cut short by
    /// the first banner's dismiss timer (QA-07).
    private func presentAreaBuiltBanner(title: String, detail: String) {
        areaBuiltBannerTitle  = title
        areaBuiltBannerDetail = detail
        withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { showAreaBuiltBanner = true }
        areaBuiltBannerGeneration += 1
        let generation = areaBuiltBannerGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard self.areaBuiltBannerGeneration == generation else { return }
            withAnimation(.easeOut(duration: 0.4)) { self.showAreaBuiltBanner = false }
        }
    }

    // MARK: Coins & weekly/monthly goals

    func earnCoins(_ amount: Int) {
        guard amount > 0 else { return }
        coins += amount
        coinsEarnedThisWeek += amount
        trackEventCoins(amount)
        if piggyBankCoins < piggyBankCap {
            // `.rounded(.up)` so even a 1-coin gain nudges the fill — it should always
            // read as progressing, never stall on rounding.
            let skim = Int((Double(amount) * piggyBankSkimRate).rounded(.up))
            piggyBankCoins = min(piggyBankCap, piggyBankCoins + skim)
        }
    }

    // MARK: Piggy bank (Gap_Analysis_Round2 3.4)

    var isPiggyBankFull: Bool { piggyBankCoins >= piggyBankCap }

    /// Cracks the bank once full, paying its fill as coins. Returns false if it
    /// isn't full yet or the player can't afford the Dog Tag price.
    @discardableResult
    func crackPiggyBank() -> Bool {
        guard isPiggyBankFull, kibbleEngine.dogTags >= piggyBankCrackCostDogTags else { return false }
        kibbleEngine.dogTags -= piggyBankCrackCostDogTags
        updateAllAfterSpend(kind: .dogTags, amount: piggyBankCrackCostDogTags)
        earnCoins(piggyBankCoins)
        // Reset after the payout (not before) so the payout itself doesn't get
        // re-skimmed into a bank that's supposed to start back at zero.
        piggyBankCoins = 0
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        persist()
        return true
    }

    // MARK: Free chest (Gap_Analysis_Round2 3.6)

    var isFreeChestReady: Bool { freeChestReadyAt <= Date() }
    /// Derived live from `freeChestReadyAt`, never ticked by hand — see
    /// `ProducerTile.readyAt`'s doc comment for why.
    var freeChestTimeRemaining: Double { max(0, freeChestReadyAt.timeIntervalSinceNow) }

    // MARK: Family spawner cooldown (specs/Spec_SpawnerCooldown.md)

    /// Where the "skip the wait?" alert is pending; nil when none is.
    var pendingSpawnerSkip: GridPosition?

    /// Tapping a cooling family spawner. The skip is a Dog Tag spend, so it is a
    /// monetization surface and stays silent until D7's gate opens — before that
    /// the tap just selects and the 30 seconds run out on their own.
    func requestSpawnerSkip(at pos: GridPosition) {
        guard isMonetizationUnlocked else { return }
        pendingSpawnerSkip = pos
    }

    /// Pays `familySpawnerCooldownSkipDogTags` to end the cooldown at `pos` now.
    /// Returns false (charging nothing) if there is no cooling family spawner
    /// there or the player cannot afford it.
    @discardableResult
    func skipSpawnerCooldown(at pos: GridPosition) -> Bool {
        guard isMonetizationUnlocked,
              var tile = boardState.producer(at: pos),
              tile.level == .familySpawner, !tile.isReady,
              kibbleEngine.dogTags >= familySpawnerCooldownSkipDogTags else { return false }
        kibbleEngine.dogTags -= familySpawnerCooldownSkipDogTags
        updateAllAfterSpend(kind: .dogTags, amount: familySpawnerCooldownSkipDogTags)
        tile.readyAt = .distantPast
        boardState.setProducer(tile, at: pos)
        return true
    }

    /// A tile's readiness is derived from `readyAt`, so nothing re-renders the
    /// board when a cooldown simply runs out. Rewriting the tile once at that
    /// moment brings the tap shimmer back on time. Skipped if the wait was
    /// skipped or restarted meanwhile (`readyAt` no longer matches).
    private func scheduleSpawnerCooldownRefresh(at pos: GridPosition, readyAt: Date) {
        let delay = max(0, readyAt.timeIntervalSinceNow) + 0.1
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, let tile = self.boardState.producer(at: pos),
                  tile.readyAt == readyAt else { return }
            self.boardState.setProducer(tile, at: pos)
        }
    }

    /// True while the "Open the chest early?" confirmation is showing.
    var pendingFreeChestSkip = false

    /// What a tap on the free-chest tray tile does. A ready chest is free and
    /// opens at once. Opening it early is a Dog Tag spend, so, like the spawner
    /// cooldown skip (`requestSpawnerSkip`), it is a monetization surface: it
    /// stays silent until D7's gate opens, and after that it asks first instead
    /// of charging on a single tap. Before the gate the tap only says when the
    /// chest will be ready.
    func tapFreeChest() {
        if isFreeChestReady {
            claimOrSkipFreeChest()
        } else if isMonetizationUnlocked {
            pendingFreeChestSkip = true
        } else {
            let minutes = Int((freeChestTimeRemaining / 60).rounded(.up))
            let text = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
            enqueueToast(Toast(kind: .info("Free chest ready in \(text)")))
        }
    }

    /// Claims the chest for free if ready, or pays `freeChestSkipCostDogTags`
    /// to claim it early. Either way, delivers a toolbox item (Gap_Analysis_
    /// Round2 3.3) and restarts the cooldown. Returns false if not ready and
    /// unaffordable, not ready and monetization is still locked (D7), or
    /// there's nowhere to put the chest. The tray tile reaches the paid path
    /// only through `tapFreeChest()`'s confirmation.
    @discardableResult
    func claimOrSkipFreeChest() -> Bool {
        let isSkip = !isFreeChestReady
        if isSkip {
            guard isMonetizationUnlocked,
                  kibbleEngine.dogTags >= freeChestSkipCostDogTags else { return false }
        }
        let item = BoardItem(chainID: ContentRegistry.toolboxChainID, tier: 0)
        guard placeOrBankItem(item) else { return false }
        if isSkip {
            kibbleEngine.dogTags -= freeChestSkipCostDogTags
            updateAllAfterSpend(kind: .dogTags, amount: freeChestSkipCostDogTags)
        }
        freeChestReadyAt = Date().addingTimeInterval(freeChestCooldownHours * 3600)
        closeCoachMark(.freeChest)   // the claim the tip teaches
        SoundManager.shared.playQuestClaim()
        HapticManager.shared.successPattern()
        persist()
        return true
    }

    private func trackEventCoins(_ amount: Int) {
        guard let event = EventRegistry.currentEvent else { return }
        if eventProgress.eventId != event.id {
            eventProgress = EventProgress(eventId: event.id, coinsEarned: 0, claimedMilestones: [])
        }
        eventProgress.coinsEarned += amount
    }

    func claimEventMilestone(tier: Int) {
        guard let event = EventRegistry.currentEvent,
              let milestone = event.milestones.first(where: { $0.id == tier }),
              eventProgress.canClaim(milestone) else { return }
        eventProgress.claimedMilestones.append(tier)
        let kibble = withPassBonus(milestone.kibbleReward)
        // Uncapped, like every other reward-granting path — see claimInviteMilestone.
        kibbleEngine.kibble += kibble
        if milestone.dogTagsReward > 0 { kibbleEngine.dogTags += milestone.dogTagsReward }
        persist()
    }

    /// Registers/unregisters each active event's order-rider provider,
    /// diffed against `activeEvents` on every check — one provider per
    /// concurrently-active event ID (Spec_Phase6c_ConcurrentEvents.md §3.3),
    /// not just one overall. `OrderRewardRegistry` itself needed no change;
    /// it already `flatMap`s every registered provider. Launch-only for now
    /// — an event starting mid-session on a long-lived app instance won't be
    /// picked up until next launch (Spec_Phase6b_MilestoneTrack.md §3.2,
    /// flagged as a known gap rather than silently accepted; not made worse
    /// by this change).
    ///
    /// `at` defaults to `Date()` for the one production call site
    /// (`loadGame()`) — injectable so tests can exercise this against a
    /// fixed, permanent date instead of real wall-clock time. Found 18 Aug
    /// 2026: the previous hardcoded-`Date()` version made its own tests rot
    /// every time whatever real event they depended on for "genuine
    /// overlap" expired (Foster Weekend's window, twice) — using
    /// `EventScheduler`'s already-injectable `activeEvents(at:)` here
    /// instead of `EventRegistry.activeEvents` (which only ever reads real
    /// time) fixes that permanently, with zero behavior change for
    /// `loadGame()`'s own no-argument call.
    func checkEventLifecycle(at date: Date = Date()) {
        let currentIDs = Set(EventScheduler().activeEvents(at: date))
        let trackedIDs = Set(activeEventRiderProviders.keys)

        for droppedID in trackedIDs.subtracting(currentIDs) {
            if let provider = activeEventRiderProviders.removeValue(forKey: droppedID) {
                OrderRewardRegistry.unregister(provider)
            }
        }
        for newID in currentIDs.subtracting(trackedIDs) {
            let provider = EventTokenRiderProvider(eventID: newID)
            OrderRewardRegistry.register(provider)
            activeEventRiderProviders[newID] = provider
        }

        // Pins (Spec_RemoteEventData.md §5.5). Worked out first, but old pins
        // are only dropped at the end: the two blocks below still need the end
        // date of an event whose pin is about to expire.
        let catalog = EventCatalog.effective
        var pinsInForce = eventPins
        for pin in catalog.pins(activeAt: date) where pinsInForce[pin.id] == nil {
            pinsInForce[pin.id] = pin
        }

        // Parallel Board (Phase 6b, Task 3.7) — entirely separate from the
        // milestone-lane bookkeeping above, per §0.5's own registry. Same
        // launch-only posture as the rider providers: a new coordinator is
        // only created/torn down here, not on a mid-session poll.
        if let event = ParallelBoardEventRegistry.activeEvent(at: date) {
            if activeParallelBoardEvent?.eventID != event.id {
                let coordinator = ParallelBoardCoordinator(
                    eventID: event.id, chainID: event.chainID, progressTrack: progressTrack)
                if let saved = heldParallelBoardState, saved.eventID == event.id {
                    coordinator.restore(from: saved)
                }
                activeParallelBoardEvent = coordinator
            }
            // The running event takes the save's one Parallel Board slot.
            heldParallelBoardState = nil
        } else {
            let saved = activeParallelBoardEvent?.makeSaveState() ?? heldParallelBoardState
            activeParallelBoardEvent = nil
            // Dropped only when this build knows the event is over (§5.5). An
            // unknown id keeps its board: a pulled file, a lost cache or an
            // older build must not erase it.
            heldParallelBoardState = saved.flatMap {
                catalog.hasEnded($0.eventID, pins: pinsInForce, at: date) ? nil : $0
            }
        }
        // Kibble Drive (specs/Spec_KibbleDrive_Draft.md §6 step 3a) — its own
        // registry again, for the same reason Parallel Board has one: a Drive
        // never participates in the rider-provider bookkeeping above. Same
        // launch-only posture as both blocks before it; a Drive that ends
        // while the app is open is torn down on the next launch, not by a
        // mid-session poll.
        let savedDrive = kibbleDrive ?? heldKibbleDrive
        if let drive = KibbleDriveRegistry.activeEvent(at: date) {
            // A new state only when the ID differs, so a relaunch *inside* a
            // running window keeps the points already banked. `apply(_:)` has
            // already restored `kibbleDrive` from the save by the time this
            // runs (loadGame: apply -> ... -> checkEventLifecycle), so the
            // comparison is against real restored state, not a blank.
            kibbleDrive = savedDrive?.eventID == drive.id ? savedDrive : KibbleDriveState(eventID: drive.id)
            heldKibbleDrive = nil
        } else {
            // **Forfeit on close** (§2, and §7's open question 4, decided
            // 12 Sep 2026). Unclaimed rungs are lost and points do not roll
            // over, so the state is dropped outright rather than kept for a
            // later Drive to inherit. Note this is the *opposite* posture to
            // the Reward Ladder, which deliberately never expires
            // (`Spec_Phase6b_RewardLadder.md` §0) — the two differ because the
            // Ladder sells rungs directly, where the Drive sells a window in
            // which to earn them, and a window that does not close is not a
            // window. Deliberate divergence, not an inconsistency.
            //
            // "Close" means a window this build knows has ended
            // (Spec_RemoteEventData.md §5.5). Anything else is held, so that a
            // data mistake cannot erase a purchase. A held state has its own
            // ID, so it still never reaches a different Drive.
            kibbleDrive = nil
            heldKibbleDrive = savedDrive.flatMap {
                catalog.hasEnded($0.eventID, pins: pinsInForce, at: date) ? nil : $0
            }
        }

        eventPins = catalog.updatingPins(eventPins, at: date)
    }

    /// Claims a track-milestone reward, free or paid lane (Phase 6b, Pass —
    /// generalized from the Milestone track's free-lane-only
    /// `claimMilestoneTrack`, see specs/Spec_Phase6b_Pass.md §3.4). No-ops
    /// (via `ProgressTrack.claim`'s own guards) if the milestone isn't reached
    /// or is already claimed.
    ///
    /// The `passUnlockedEventIDs` guard is defense-in-depth, not the primary
    /// gate — `EventSheetView` shouldn't offer a paid-lane claim button before
    /// purchase, but `ProgressTrack.claim` itself has no concept of
    /// "unlocked," only "claimed," so this is the one place that actually
    /// enforces it.
    func claimTrackMilestone(trackID: String, milestone: Int, paidLane: Bool) {
        if paidLane {
            guard passUnlockedEventIDs.contains(trackID) else { return }
        }
        let rewards = progressTrack.claim(trackID: trackID, milestone: milestone, paidLane: paidLane)
        guard !rewards.isEmpty else { return }
        applyRewards(rewards)
        persist()
    }

    func checkWeeklyGoalReset() {
        let cal = Calendar.current
        let now = Date()
        guard let thisWeekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return }
        guard let lastReset = lastWeeklyGoalReset else { lastWeeklyGoalReset = thisWeekStart; return }
        guard lastReset < thisWeekStart else { return }
        // weeklyGoldCompletions is already incremented at claim time (claimWeeklyGoal)
        // — incrementing it again here for an already-claimed week double-counts the
        // same gold week, making the monthly chest claimable in half the real weeks.
        coinsEarnedThisWeek     = 0
        weeklyGoalBronzeClaimed = false
        weeklyGoalSilverClaimed = false
        weeklyGoalGoldClaimed   = false
        // Care Points (§4) share this boundary rather than carrying their own
        // reset — one weekly rhythm for the player, one place to get it wrong.
        // Unclaimed tiers are forfeited with the points, same as the coin goal.
        carePointsThisWeek      = 0
        claimedCarePointTiers   = []
        pendingMilestone        = nil   // its tier was just forfeited with the points
        // `kibbleDrive` is deliberately NOT reset here, and adding it to this
        // list would destroy a purchase. A Drive window can straddle the weekly
        // boundary; its ladder is scoped to the event, not to the week, and is
        // cleared on the Drive's own lifecycle instead. It is fed by the same
        // chokepoint as the line above, which is exactly why it looks like it
        // belongs here — `Spec_KibbleDrive_Draft.md` §1 names this the single
        // most likely implementation error in the feature.
        // `KibbleDriveTests.testAWeeklyResetZeroesTheCareBarButLeavesTheDriveLadderStanding`
        // fails if this changes.
        lastWeeklyGoalReset     = thisWeekStart
    }

    func checkMonthlyGoalReset() {
        let cal = Calendar.current
        let now = Date()
        guard let thisMonthStart = cal.dateInterval(of: .month, for: now)?.start else { return }
        guard let lastReset = lastMonthlyGoalReset else { lastMonthlyGoalReset = thisMonthStart; return }
        guard lastReset < thisMonthStart else { return }
        weeklyGoldCompletions = 0
        monthlyGoalClaimed    = false
        lastMonthlyGoalReset  = thisMonthStart
    }

    // MARK: Smile Points (specs/Spec_OrdersAndTasks_Draft.md §2)

    /// Banks an order's Smile value. Called from both order-claim paths.
    ///
    /// Does not `persist()` — both callers persist at the end of their own flow.
    func awardSmilePoints(_ amount: Int) {
        guard amount > 0 else { return }
        smilePointsBanked += amount
    }

    var isSmileBundleReady: Bool { smilePointsBanked >= smilePointsGoal }

    /// Progress toward the next bundle, clamped for the bar.
    var smileProgressFraction: Double {
        min(Double(smilePointsBanked) / Double(max(1, smilePointsGoal)), 1.0)
    }

    /// Claims the bundle: rolls a fresh assortment of board items, scatters
    /// them, and starts the next cycle.
    ///
    /// **Carries the remainder** rather than zeroing. The reference resets to
    /// 0/12, but banking 39 and then completing a 3-point order would otherwise
    /// throw away 2 points the player earned. Carrying is strictly kinder and
    /// costs nothing.
    ///
    /// Items route through `grantRecirculatedBoardItem`, which places to the
    /// board, falls back to inventory, and toasts `.inventoryFull` only if both
    /// are full — the same degradation the weekly chests already use, so a full
    /// board behaves consistently rather than inventing a policy for this one
    /// reward. Returns the items actually granted, for the UI to celebrate.
    @discardableResult
    func claimSmileBundle() -> [BoardItem] {
        guard isSmileBundleReady else { return [] }
        smilePointsBanked -= smilePointsGoal
        var granted: [BoardItem] = []
        for offset in smileBundleTierOffsets {
            if let item = grantRecirculatedBoardItem(tierOffset: offset,
                                                     cap: smileBundleMaxItemTier) {
                granted.append(item)
            }
        }
        SoundManager.shared.playRescueClaim()
        HapticManager.shared.successPattern()
        persist()
        return granted
    }

    // MARK: Care Points (specs/Spec_OrdersAndTasks_Draft.md §4)

    /// Banks Care Points for a completed task. The single chokepoint every
    /// award site routes through, so there is exactly one place to audit what
    /// feeds the bar — and, since `Spec_KibbleDrive_Draft.md` §6 step 2, the
    /// one place that broadcasts to everything reading player activity.
    ///
    /// **The subscribers are non-rivalrous: points are copied, never moved.**
    /// A running Kibble Drive credits the same `amount` the weekly bar does,
    /// and neither consumes the other. That is the whole architectural idea of
    /// §1 — the player's activity produces exactly the points it produced
    /// before this change, and more things read them. No new faucet, no new
    /// earning site, no retune of `carePointsPerOrder` and friends (§8 puts
    /// all three out of scope), so `EconomySimulation`'s faucet model is
    /// untouched by the broadcast itself.
    ///
    /// **The Drive accrues whether or not it has been purchased** (§2, and
    /// §7's open question 3, decided 12 Sep 2026). An unpurchased player
    /// watches the ladder fill with every rung locked, and that
    /// visible-but-locked accumulation *is* the offer — the same coercive
    /// posture the Reward Ladder already adopted, applied to effort rather
    /// than a padlock. Gating accrual on `purchased` would also make a late
    /// buyer unable to finish, which is §7's open question 5 made worse.
    ///
    /// **`kibbleDrive` being non-nil means a Drive is running.** Accrual is
    /// deliberately not window-checked here: scoping state to a live event is
    /// the event lifecycle's job, and it must clear or replace this field at
    /// the window boundary. Adding a second, redundant window test in the
    /// chokepoint would let the two disagree.
    ///
    /// Does not `persist()` — every caller is already inside a flow that
    /// persists once at the end (claiming a quest, sweeping the dailies,
    /// claiming an order), and persisting here would double the disk write on
    /// each of them.
    func awardCarePoints(_ amount: Int) {
        guard amount > 0 else { return }
        let before = carePointsThisWeek
        carePointsThisWeek += amount
        kibbleDrive?.points += amount
        raiseMilestoneIfCrossed(from: before, to: carePointsThisWeek)
    }

    // MARK: Milestone takeover (specs/Spec_MilestoneTakeover.md)

    /// The Care Points tier whose takeover is on screen, or nil. Ephemeral by
    /// design: if the app closes before it is seen, the tier is simply still
    /// claimable in the panel.
    var pendingMilestone: CarePointTier?

    /// Raises the takeover for the highest unclaimed tier whose threshold the
    /// award just crossed. One takeover, never a queue; a later crossing while
    /// one is showing can only raise it.
    private func raiseMilestoneIfCrossed(from before: Int, to after: Int) {
        let crossed = CarePointTier.allCases.filter {
            before < $0.pointsNeeded && after >= $0.pointsNeeded && !isCarePointTierClaimed($0)
        }
        guard let highest = crossed.last else { return }
        if let current = pendingMilestone, current.rawValue >= highest.rawValue { return }
        pendingMilestone = highest
    }

    /// "Later": close it; the tiers stay claimable in the Care Points panel.
    func dismissMilestone() {
        pendingMilestone = nil
    }

    /// "Claim": every claimable tier up to the one shown, through the same
    /// chokepoint the panel uses, then close.
    func claimMilestone() {
        guard let shown = pendingMilestone else { return }
        for tier in claimableCarePointTiers where tier.rawValue <= shown.rawValue {
            claimCarePointTier(tier)
        }
        pendingMilestone = nil
    }

    // MARK: Kibble Drive (specs/Spec_KibbleDrive_Draft.md)

    /// Points a late buyer is granted on purchase, to compensate for the slice
    /// of the window that had already elapsed (§7 open question 5, decided
    /// 12 Sep 2026 — a catch-up grant rather than a hard stop on late sales).
    ///
    /// **Accrue-always shrank this problem before the grant was written.** §7
    /// posed the grievance assuming a day-3 buyer had nothing banked; since
    /// §6b they keep every point earned from window open, so what a late
    /// purchase actually costs is remaining *earning time*, not progress. The
    /// grant therefore closes a gap against par rather than handing over a
    /// ladder.
    ///
    /// Self-limiting by construction — see `kibbleDriveCatchUpCap` for why a
    /// flat top-up to par is unsafe. Returns 0 for a buyer who never played,
    /// and 0 for one already at or above par.
    func kibbleDriveCatchUpGrant(at date: Date = Date()) -> Int {
        guard let drive = kibbleDrive,
              let event = KibbleDriveRegistry.activeEvent(at: date),
              event.id == drive.eventID else { return 0 }
        let elapsedDays = max(0, date.timeIntervalSince(event.startDate)) / 86400
        let par = Double(kibbleDrivePointsPerDay) * elapsedDays
        let shortfall = max(0, par - Double(drive.points))
        let ceiling = Double(drive.points) * kibbleDriveCatchUpCap
        return Int(min(shortfall, ceiling))
    }

    /// Flips the running Drive to purchased and applies the catch-up grant.
    ///
    /// Refuses outright when the captured event no longer matches the running
    /// Drive — see `pendingKibbleDriveEventID`. That covers both halves of the
    /// TOCTOU gap: a window that closed during the purchase sheet (no Drive at
    /// all) and one that closed and was replaced (a *different* Drive). Both
    /// leave the player charged with nothing unlocked, which is bad, but
    /// silently unlocking a Drive they did not buy is worse and unrecoverable.
    /// §7's open question 5 names the refund path as still missing either way.
    ///
    /// Idempotent: a redelivered transaction (StoreKit can replay one through
    /// `listenForTransactions()` after a relaunch) must not grant twice, so an
    /// already-purchased Drive is left alone.
    func applyKibbleDrivePurchase(at date: Date = Date()) {
        defer { pendingKibbleDriveEventID = nil }
        guard var drive = kibbleDrive else { return }
        if let captured = pendingKibbleDriveEventID, captured != drive.eventID { return }
        guard !drive.purchased else { return }
        drive.points += kibbleDriveCatchUpGrant(at: date)
        drive.purchased = true
        kibbleDrive = drive
    }

    /// Whether the Drive's real buy control may be offered right now: a Drive
    /// is running, it is unbought, and monetization is unlocked.
    ///
    /// The tile is deliberately visible before monetization unlocks (decided
    /// 8 Oct 2026), so this is the one place D7's "no monetization in session
    /// one" is kept for the Drive. It lives on the view model rather than
    /// inline in the panel so it can be unit-tested: a Debug build has no
    /// StoreKit configuration, so the price button never renders and the gate
    /// cannot be checked by eye (`Spec_KibbleDrive_Draft.md` §6h).
    var isKibbleDriveBuyAvailable: Bool {
        guard let drive = kibbleDrive, !drive.purchased else { return false }
        return isMonetizationUnlocked
    }

    /// Whether the Event Pass offer may be shown on an event's sheet: the
    /// pass for that event is not already bought, and monetization is
    /// unlocked.
    ///
    /// The event tile and its free lane stay visible before monetization
    /// unlocks (they are not offers), so this is the one place D7's "no
    /// monetization in session one" is kept for the Event Pass, the same way
    /// `isKibbleDriveBuyAvailable` keeps it for the Drive. On the view model
    /// so it can be unit-tested: a Debug build has no StoreKit configuration,
    /// so the price button never renders and cannot be checked by eye.
    func isEventPassOfferAvailable(eventID: String) -> Bool {
        guard !passUnlockedEventIDs.contains(eventID) else { return false }
        return isMonetizationUnlocked
    }

    /// Rungs of the running Drive the player could claim right now: purchased,
    /// enough points, not already claimed. Empty when no Drive is running or it
    /// has not been bought — points accrue regardless (§2), but nothing is
    /// claimable until the purchase.
    var kibbleDriveClaimableRungs: [TrackMilestone] {
        guard let drive = kibbleDrive, drive.purchased else { return [] }
        return KibbleDriveLadder.rungs.filter {
            drive.points >= $0.threshold && !drive.claimedRungs.contains($0.index)
        }
    }

    /// Claims one rung of the running Drive (§2: tapped one at a time, never
    /// auto-claimed). Paid straight through `applyRewards`, so kibble lands
    /// raw — no Pass bonus, since §3.5's margin is computed against the
    /// listed 540.
    ///
    /// Marks the rung claimed before paying, so a re-entrant or repeated tap
    /// cannot pay twice.
    func claimKibbleDriveRung(index: Int) {
        guard var drive = kibbleDrive, drive.purchased,
              let rung = KibbleDriveLadder.rungs.first(where: { $0.index == index }),
              drive.points >= rung.threshold,
              !drive.claimedRungs.contains(index) else { return }
        drive.claimedRungs.append(index)
        kibbleDrive = drive
        applyRewards(rung.paidRewards)
        persist()
    }

    /// Highest tier reached, and whether each is claimable right now.
    var carePointTiersReached: [CarePointTier: Bool] {
        Dictionary(uniqueKeysWithValues: CarePointTier.allCases.map {
            ($0, carePointsThisWeek >= $0.pointsNeeded)
        })
    }

    func isCarePointTierClaimed(_ tier: CarePointTier) -> Bool {
        claimedCarePointTiers.contains(tier.rawValue)
    }

    /// The next unclaimed tier, for the progress bar's target. `nil` once every
    /// tier this week has been claimed.
    var nextCarePointTier: CarePointTier? {
        CarePointTier.allCases.first { !isCarePointTierClaimed($0) }
    }

    var claimableCarePointTiers: [CarePointTier] {
        CarePointTier.allCases.filter {
            carePointsThisWeek >= $0.pointsNeeded && !isCarePointTierClaimed($0)
        }
    }

    /// Rewards are Dog Tags / XP / card packs only — deliberately no kibble and
    /// no coins, so this chest sits outside the tuned kibble and coin faucets.
    /// See `CarePointTier`'s doc comment for why.
    func claimCarePointTier(_ tier: CarePointTier) {
        guard carePointsThisWeek >= tier.pointsNeeded,
              !isCarePointTierClaimed(tier) else { return }
        claimedCarePointTiers.append(tier.rawValue)
        kibbleEngine.dogTags += tier.dogTagReward
        grantXP(tier.xpReward)
        if let pack = tier.cardPack { pendingCardPacks.append(pack) }
        persist()
    }

    func claimWeeklyGoal(tier: WeeklyGoalTier) {
        let reached = weeklyGoalReached
        switch tier {
        case .bronze:
            guard reached.bronze && !weeklyGoalBronzeClaimed else { return }
            weeklyGoalBronzeClaimed = true
        case .silver:
            guard reached.silver && !weeklyGoalSilverClaimed else { return }
            weeklyGoalSilverClaimed = true
        case .gold:
            guard reached.gold && !weeklyGoalGoldClaimed else { return }
            weeklyGoalGoldClaimed = true
            weeklyGoldCompletions += 1
        }
        let multiplier = cachedActiveBonuses.weeklyRewardDoubled && tier != .bronze ? 2 : 1
        kibbleEngine.kibble  += tier.baseKibbleReward * multiplier
        kibbleEngine.dogTags += tier.dogTagReward
        grantXP(tier.xpReward)
        for _ in 0..<tier.toolboxCount { placeToolbox() }
        // Recirculation (Task 2.3b): chests pay board items, richer the higher the tier.
        for _ in 0..<tier.boardItemCount {
            grantRecirculatedBoardItem(tierOffset: tier.boardItemTierOffset)
        }
        persist()
    }

    func claimMonthlyGoal() {
        guard monthlyGoalReached && !monthlyGoalClaimed else { return }
        monthlyGoalClaimed = true
        kibbleEngine.kibble  += 50
        kibbleEngine.dogTags += 20
        grantXP(200)
        for _ in 0..<3 { placeToolbox() }
        // The month's chest is the single richest recirculation payout (Task 2.3b).
        for _ in 0..<2 { grantRecirculatedBoardItem(tierOffset: 1) }
        persist()
    }

    // MARK: Active bonuses

    private func recalcActiveBonuses() {
        var result = UpgradeBonus()
        for area in sanctuaryAreas {
            let level = areaUpgradeLevels[area.id] ?? 0
            for (i, upgrade) in area.upgrades.enumerated() where i < level {
                result = result.merging(upgrade.bonus)
            }
        }
        // VIP ladder (Gap_Analysis_Round2 3.7): every tier at or below the
        // current level stays active, same accumulation as the map upgrades above.
        for tier in vipTiers where tier.level <= commerce.vipLevel {
            result = result.merging(tier.bonus)
        }
        cachedActiveBonuses = result
    }

    // MARK: Area upgrades

    func isUpgradeAvailable(_ area: SanctuaryArea, tier: Int) -> Bool {
        guard completedAreaIDs.contains(area.id) else { return false }
        guard tier < area.upgrades.count else { return false }
        let currentLevel = areaUpgradeLevels[area.id] ?? 0
        return tier == currentLevel
    }

    func canAffordUpgrade(_ area: SanctuaryArea, tier: Int) -> Bool {
        guard tier < area.upgrades.count else { return false }
        let upgrade = area.upgrades[tier]
        guard coins >= upgrade.coinCost else { return false }
        return upgrade.materialCosts.allSatisfy { cost in
            inventoryStore.countMaterial(chainID: cost.chainID, tier: cost.tier) >= cost.count
        }
    }

    func upgradeArea(_ area: SanctuaryArea) {
        let tier = areaUpgradeLevels[area.id] ?? 0
        guard isUpgradeAvailable(area, tier: tier), canAffordUpgrade(area, tier: tier) else { return }
        let upgrade = area.upgrades[tier]
        coins -= upgrade.coinCost
        for cost in upgrade.materialCosts {
            for _ in 0..<cost.count {
                inventoryStore.consumeFromToolInventory(chainID: cost.chainID, tier: cost.tier)
            }
        }
        areaUpgradeLevels[area.id] = tier + 1
        recalcActiveBonuses()
        adoptionBoardCoordinator.syncOrderSlots(count: adoptionOrderCount,
                                                unlockedChainIDs: progression.unlockedAnimalChainIDs,
                                                playerLevel: progression.playerLevel)
        if cachedActiveBonuses.areaEventCoins > 0 { earnCoins(cachedActiveBonuses.areaEventCoins) }
        presentAreaBuiltBanner(title: "\(area.displayName) Upgraded!", detail: upgrade.bonus.primaryDescription)
        persist()
    }

    // MARK: IAP

    func applyPurchase(_ product: IAPProduct, priceUSD: Decimal) {
        if let k = product.kibbleAmount { kibbleEngine.kibble  += k }
        if let t = product.dogTagAmount { kibbleEngine.dogTags += t }
        if let ep = product.energyPackContents {
            // The pack's kibble arrives as Kibble Crates, not a credit (cards and chests
            // stage 5). A crate that has nowhere to go falls back to its whole raw value.
            kibbleEngine.dogTags += ep.dogTags
            for _ in 0..<ep.spawnerCount { placeProducerReward(ep.spawnerLevel) }
            for size in ep.crates {
                placeProducerReward(ProducerTile.kibbleCrate(size), fallbackKibble: size.kibbleValue)
            }
            earnCardPack(ep.cardPack)
        }
        if product == .sanctuaryPass {
            isPassActive = true
            claimPassDaily()
        }
        if product == .eventPass {
            // Prefer the event captured when the purchase was *started*, not
            // whichever event happens to be active now that it's resolved —
            // see pendingEventPassEventID's doc comment for why that gap is
            // real. Falls back to activeEvents.first?.id for a grant with no
            // matching button tap this session. No active event either way
            // -> safe no-op; the storefront must never offer this purchase
            // out of context (§3.3).
            if let eventID = pendingEventPassEventID ?? activeEvents.first?.id {
                passUnlockedEventIDs.insert(eventID)
            }
            pendingEventPassEventID = nil
        }
        if product == .rewardLadderRung {
            // Same captured-at-tap-time preference as eventPass above — see
            // pendingRewardLadderRung's doc comment. Unlike Milestone/Pass,
            // both lanes claim immediately on purchase rather than requiring
            // a separate claim tap (specs/Spec_Phase6b_RewardLadder.md §3.1):
            // the reference mechanic's whole psychology is that buying
            // instantly releases what was visibly locked.
            let nextRung = pendingRewardLadderRung ?? (progressTrack.progress(trackID: rewardLadderTrackID) + 1)
            pendingRewardLadderRung = nil
            progressTrack.advance(trackID: rewardLadderTrackID, by: 1)
            let paid = progressTrack.claim(trackID: rewardLadderTrackID, milestone: nextRung - 1, paidLane: true)
            let free = progressTrack.claim(trackID: rewardLadderTrackID, milestone: nextRung - 1, paidLane: false)
            applyRewards(paid + free)
        }
        if product == .kibbleDrive {
            applyKibbleDrivePurchase()
        }
        // Task 1.4 (Phase 1) — record only, no behaviour change based on these values yet.
        //
        // Sanctuary Pass subscription renewals also arrive here via
        // StoreManager.listenForTransactions() and count as a purchase each time,
        // same as any other IAP. That's correct for lifetime spend, but it distorts
        // commerce.averagePurchaseMicros — a player who bought one large pack and
        // then rides a $4.99/mo pass for a year accumulates twelve small "purchases"
        // that drag the average well below what any single purchase looked like.
        // Phase 3 uses averagePurchaseMicros to size contextual offers, so whether
        // renewals should count toward it (vs. only toward hasEverPurchased /
        // totalSpendMicros) is an open targeting decision for that phase — not
        // changing the recording behaviour here.
        let oldVIPLevel = commerce.vipLevel
        commerce.purchaseCount += 1
        commerce.totalSpendMicros += Int(truncating: NSDecimalNumber(decimal: priceUSD * 1_000_000))
        commerce.lastPurchaseDate = Date()
        grantVIPTiersIfNewlyReached(since: oldVIPLevel)
        // BUG-02-class fix: every grant above (kibble, dog tags, Sanctuary Pass,
        // Event Pass unlock) was only ever applied in memory. Consumable IAPs in
        // particular have no recovery path once StoreManager.purchase() finishes
        // the transaction — a crash before some unrelated action happens to
        // persist() would silently and permanently lose a paid purchase.
        persist()
    }

    // MARK: VIP ladder (Gap_Analysis_Round2 3.7)

    var vipLevel: Int { commerce.vipLevel }
    /// The next tier to reach, or `nil` if already at the top.
    var nextVIPTier: VIPTier? { vipTiers.first { $0.level > vipLevel } }
    /// Progress toward `nextVIPTier`, for a progress bar — `1.0` at max level.
    var vipProgressFraction: Double {
        guard let next = nextVIPTier else { return 1.0 }
        let floor = vipTiers.first { $0.level == vipLevel }?.thresholdMicros ?? 0
        let span = Double(next.thresholdMicros - floor)
        guard span > 0 else { return 0 }
        return min(1, max(0, Double(commerce.totalSpendMicros - floor) / span))
    }

    /// Grants every tier's one-time reward between `oldLevel` (exclusive) and
    /// the new `commerce.vipLevel` (inclusive) — a single purchase can cross
    /// more than one threshold at once, so this never skips one silently.
    /// Permanent bonuses apply automatically via `recalcActiveBonuses`, which
    /// re-sums every tier at or below the current level every time it runs.
    private func grantVIPTiersIfNewlyReached(since oldLevel: Int) {
        let newLevel = commerce.vipLevel
        guard newLevel > oldLevel else { return }
        let crossed = vipTiers.filter { $0.level > oldLevel && $0.level <= newLevel }
        for tier in crossed {
            kibbleEngine.kibble  += tier.kibbleReward
            kibbleEngine.dogTags += tier.dogTagReward
            earnCoins(tier.coinReward)
        }
        recalcActiveBonuses()
        if let top = crossed.last {
            presentAreaBuiltBanner(title: "VIP \(top.level)!", detail: top.bonus.primaryDescription)
        }
    }
}
