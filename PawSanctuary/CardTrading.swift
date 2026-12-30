//
//  CardTrading.swift
//  PawSanctuary
//
//  Data models and infrastructure for duplicate card trading via Game Center.
//
//  SWITCHED OFF for launch: `cardTradingEnabled` (bottom of AnimalSpecies.swift,
//  owner Q23 (b)). Turn it on only after the steps below and the privacy declarations.
//
//  SETUP REQUIRED before trading goes live (apart from that switch, the code below is
//  fully wired — these are Xcode/dashboard configuration steps only):
//    1. Enable "Game Center" capability in Xcode → Signing & Capabilities.
//    2. Enable "iCloud" capability → check "CloudKit" service → create/select a container.
//       (Separate from the Key-Value Storage capability GameStore uses.)
//    3. In the CloudKit Dashboard (or on first save from a debug build, which
//       auto-creates the schema), confirm the "CardTrade" record type has fields:
//       cardID(String), fromPlayerID(String), fromDisplayName(String),
//       toPlayerID(String), toDisplayName(String), sentAt(Date), status(String).
//       Mark `toPlayerID` and `status` as **Queryable** in the schema — the
//       fetchIncoming query below filters on both and CloudKit rejects predicates
//       on non-queryable fields.
//    4. Deploy the schema from Development to Production before release.
//    5. SECURITY — do this before release, not after:  `database` below is the
//       **public** database, meaning by default any authenticated iCloud user
//       (not just Game Center friends) can write a "CardTrade" record directly
//       via the CloudKit API, naming any `toPlayerID` and any `cardID` from the
//       (public, bundled) CardRegistry. There is no server here to validate that
//       write, so CloudKit's own Security Roles are the only real enforcement
//       point. In CloudKit Dashboard → your container → Schema → Security Roles,
//       for the "CardTrade" record type:
//         - "World" role: Read only if you rely on public querying, otherwise
//           remove entirely. No Create/Write.
//         - "Authenticated" (_icloud) role: Create allowed (needed for
//           `upload`/`markClaimed`), but understand this still lets any signed-in
//           iCloud user forge a record — Security Roles can't check "is this
//           sender actually the recipient's Game Center friend." That check is
//           done client-side in `MergeBoardViewModel.refreshIncomingTrades` /
//           `claimIncomingTrade` as defense-in-depth, not a substitute for
//           locking down write access here.
//       Treat trades as a moderate-trust feature (like Skyrim save-editing, but
//       able to touch another player's inventory) rather than a fully server-
//       verified transaction — a determined attacker on the recipient's own
//       friends list can still forge a trade from a real friend ID.
//

import CloudKit
import GameKit
import SwiftUI

// ============================================================
// MARK: - DATA MODELS
// ============================================================

enum CardTradeStatus: String, Codable, Equatable {
    case pending   // sent, not yet claimed by recipient
    case claimed   // recipient has claimed the card
}

struct CardTrade: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    let cardID: String
    let fromPlayerID: String
    let fromDisplayName: String
    let toPlayerID: String
    let toDisplayName: String
    let sentAt: Date
    var status: CardTradeStatus

    var cardDefinition: CardDefinition? { CardRegistry.cardsByID[cardID] }
}

// ============================================================
// MARK: - CLOUDKIT MAPPING
// ============================================================

extension CardTrade {
    static let recordType = "CardTrade"

    /// The record's identity is the trade's own UUID, so `markClaimed` can fetch
    /// it directly by ID instead of needing a second query.
    var recordID: CKRecord.ID { CKRecord.ID(recordName: id.uuidString) }

    func toCKRecord() -> CKRecord {
        let record = CKRecord(recordType: Self.recordType, recordID: recordID)
        record["cardID"]          = cardID as CKRecordValue
        record["fromPlayerID"]    = fromPlayerID as CKRecordValue
        record["fromDisplayName"] = fromDisplayName as CKRecordValue
        record["toPlayerID"]      = toPlayerID as CKRecordValue
        record["toDisplayName"]   = toDisplayName as CKRecordValue
        record["sentAt"]          = sentAt as CKRecordValue
        record["status"]          = status.rawValue as CKRecordValue
        return record
    }

    /// Reconstructs a trade from a fetched record. `nil` if the record is missing
    /// an expected field or holds an unrecognised status — treated as unusable by callers.
    init?(record: CKRecord) {
        guard let id = UUID(uuidString: record.recordID.recordName),
              let cardID          = record["cardID"] as? String,
              let fromPlayerID    = record["fromPlayerID"] as? String,
              let fromDisplayName = record["fromDisplayName"] as? String,
              let toPlayerID      = record["toPlayerID"] as? String,
              let toDisplayName   = record["toDisplayName"] as? String,
              let sentAt          = record["sentAt"] as? Date,
              let statusRaw       = record["status"] as? String,
              let status          = CardTradeStatus(rawValue: statusRaw)
        else { return nil }

        self.id = id
        self.cardID = cardID
        self.fromPlayerID = fromPlayerID
        self.fromDisplayName = fromDisplayName
        self.toPlayerID = toPlayerID
        self.toDisplayName = toDisplayName
        self.sentAt = sentAt
        self.status = status
    }
}

/// Lightweight Game Center friend record (safe to store locally).
struct GameCenterFriend: Identifiable, Codable, Equatable {
    let id: String          // GKPlayer.gamePlayerID
    let alias: String
    let displayName: String
}

// ============================================================
// MARK: - GAME CENTER AUTH
// ============================================================

/// Call once on app launch. Sets up the GC auth handler and notifies the
/// ViewModel when authentication state changes.
///
/// Two distinct GameKit behaviors were causing the app to freeze (touches stop
/// responding; only the hardware Home button still works) as soon as any screen
/// touched Game-Center-gated state:
///
/// 1. `authenticateHandler` is called with a non-nil `viewController` whenever Game
///    Center needs to show its own sign-in UI. That view controller is the app's
///    responsibility to present — dropping it (as the previous `{ _, error in ... }`
///    did) leaves GameKit holding UI it can never show.
/// 2. GameKit's `GKAccessPoint` — its own floating overlay/banner UI — defaults to
///    active. Confirmed via device log (`Requesting welcome banner presentation in
///    overlay`, `Unhiding access point in overlay`) that this overlay window sits on
///    top of the app and swallows touch input even while showing nothing visible in
///    a screenshot. This app has entirely custom trading UI and never wants Game
///    Center's own overlay, so it must be explicitly disabled.
@MainActor
func authenticateGameCenter(onAuthenticated: @escaping (String, String) -> Void) {
    GKAccessPoint.shared.isActive = false
    GKLocalPlayer.local.authenticateHandler = { viewController, error in
        if let viewController {
            gameCenterRootViewController()?.present(viewController, animated: true)
            return
        }
        if let error {
            print("[GameCenter] Auth error: \(error.localizedDescription)")
            return
        }
        let player = GKLocalPlayer.local
        if player.isAuthenticated {
            onAuthenticated(player.gamePlayerID, player.alias)
        }
    }
}

/// The active window's root view controller, used only to present Game Center's
/// own sign-in UI when GameKit hands one to `authenticateHandler`.
@MainActor
private func gameCenterRootViewController() -> UIViewController? {
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.isKeyWindow }?
        .rootViewController
}


/// Loads and converts friends entirely outside @MainActor isolation — older
/// SDKs (pre-iOS 26) don't mark `GKPlayer`/`[GKPlayer]` Sendable, so the raw
/// result can never cross back into `loadGameCenterFriends`. Only the
/// Sendable `GameCenterFriend` values it returns do.
private nonisolated func fetchGameCenterFriends() async throws -> [GameCenterFriend] {
    let players = try await GKLocalPlayer.local.loadFriends()
    return players.map {
        GameCenterFriend(id: $0.gamePlayerID,
                         alias: $0.alias,
                         displayName: $0.displayName)
    }
}

/// Fetches the local player's Game Center friends.
/// Requires the Game Center entitlement and user consent.
@MainActor
func loadGameCenterFriends() async -> [GameCenterFriend] {
    guard GKLocalPlayer.local.isAuthenticated else { return [] }
    do {
        return try await fetchGameCenterFriends()
    } catch {
        print("[GameCenter] loadFriends error: \(error.localizedDescription)")
        return []
    }
}

// ============================================================
// MARK: - CLOUD BACKEND
// ============================================================
//
// Public-database CloudKit calls. Degrades gracefully (logs + returns empty/no-op)
// when the user isn't signed into iCloud or the container isn't yet provisioned —
// mirrors the guard pattern GameStore uses for its iCloud KVS sync.

enum CardTradeBackend {

    /// True only when trading is switched on and the device has an iCloud account signed in. Doesn't guarantee
    /// the CloudKit capability/container is provisioned, but avoids firing doomed
    /// network calls when the user isn't signed into iCloud at all.
    private static var isCloudAvailable: Bool {
        canUseCloud(tradingEnabled: cardTradingEnabled,
                    hasICloudAccount: FileManager.default.ubiquityIdentityToken != nil)
    }

    static func canUseCloud(tradingEnabled: Bool, hasICloudAccount: Bool) -> Bool {
        tradingEnabled && hasICloudAccount
    }

    private static var database: CKDatabase { CKContainer.default().publicCloudDatabase }

    /// Uploads a newly-created trade so the recipient's device can fetch it.
    /// Returns whether the record actually reached CloudKit — callers that
    /// already spent the card locally need this to roll back on failure.
    @discardableResult
    static func upload(_ trade: CardTrade) async -> Bool {
        guard isCloudAvailable else {
            print("[CardTradeBackend] upload skipped — no iCloud account signed in")
            return false
        }
        do {
            _ = try await database.save(trade.toCKRecord())
            return true
        } catch {
            print("[CardTradeBackend] upload failed for trade \(trade.id): \(error.localizedDescription)")
            return false
        }
    }

    /// Fetches trades where toPlayerID == playerID and status == "pending".
    static func fetchIncoming(for playerID: String) async -> [CardTrade] {
        guard isCloudAvailable else { return [] }
        let predicate = NSPredicate(format: "toPlayerID == %@ AND status == %@",
                                     playerID, CardTradeStatus.pending.rawValue)
        return await runQuery(predicate: predicate, context: "fetchIncoming for \(playerID)")
    }

    /// Fetches every trade this player has sent, any status. Lets the sender's device
    /// pick up the `.claimed` transition the recipient wrote via `markClaimed`.
    static func fetchOutgoing(for playerID: String) async -> [CardTrade] {
        guard isCloudAvailable else { return [] }
        let predicate = NSPredicate(format: "fromPlayerID == %@", playerID)
        return await runQuery(predicate: predicate, context: "fetchOutgoing for \(playerID)")
    }

    private static func runQuery(predicate: NSPredicate, context: String) async -> [CardTrade] {
        let query = CKQuery(recordType: CardTrade.recordType, predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "sentAt", ascending: false)]
        do {
            let (matchResults, _) = try await database.records(matching: query)
            return matchResults.compactMap { _, result in
                guard case .success(let record) = result else { return nil }
                return CardTrade(record: record)
            }
        } catch {
            print("[CardTradeBackend] \(context) failed: \(error.localizedDescription)")
            return []
        }
    }

    /// Updates the trade record to status = "claimed" so the sender's device (on its
    /// next fetch of its own outgoing trades) can reflect the claim.
    ///
    /// Retries a few times on failure: this call is fired-and-forgotten from
    /// `claimIncomingTrade` right after granting the card locally, and the
    /// local `claimedTradeIDs` guard against re-granting is itself capped and
    /// evictable (`maxClaimedTradeIDs`) — a single silently-swallowed network
    /// failure here would leave the CloudKit record "pending" indefinitely,
    /// widening the window in which that eviction could let the same trade be
    /// claimed a second time. A bounded retry doesn't eliminate that window,
    /// but it closes the common case (one transient failure).
    static func markClaimed(tradeID: UUID) async {
        guard isCloudAvailable else { return }
        let recordID = CKRecord.ID(recordName: tradeID.uuidString)
        let maxAttempts = 3
        for attempt in 1...maxAttempts {
            do {
                let record = try await database.record(for: recordID)
                record["status"] = CardTradeStatus.claimed.rawValue as CKRecordValue
                _ = try await database.save(record)
                return
            } catch {
                print("[CardTradeBackend] markClaimed failed for \(tradeID) (attempt \(attempt)/\(maxAttempts)): \(error.localizedDescription)")
                if attempt < maxAttempts { try? await Task.sleep(nanoseconds: 500_000_000) }
            }
        }
    }
}
