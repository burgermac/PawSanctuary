//
//  PlayStatsDelivery.swift
//  PawSanctuary
//
//  Sends a play stats report to the developer through CloudKit when the player
//  taps Send, and deletes it again when the player asks.
//
//  **Switched off** until the steps in `docs/privacy/cloudkit-setup.md` are
//  done. By default CloudKit lets anyone read public-database records, so the
//  record type must be locked down first. And without the iCloud entitlement,
//  touching `CKContainer` can crash, so nothing here may touch it while off.
//
//  Nothing is queued, retried or sent in the background.
//

import CloudKit
import Foundation
import Observation

enum PlayStatsDelivery {
    static let isEnabled = false
    static let recordType = "PlayStatsReport"
    /// The only field the app sets. CloudKit adds its own record ID, times and
    /// the sender's app-specific user record ID.
    static let reportKey = "report"
}

protocol PlayStatsStore: Sendable {
    func isAccountAvailable() async -> Bool
    func save(id: String, report: String) async throws
    /// Succeeds if the record is already gone.
    func delete(id: String) async throws
}

struct CloudKitPlayStatsStore: PlayStatsStore {
    private var container: CKContainer { CKContainer.default() }

    func isAccountAvailable() async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    func save(id: String, report: String) async throws {
        let record = CKRecord(recordType: PlayStatsDelivery.recordType,
                              recordID: CKRecord.ID(recordName: id))
        record[PlayStatsDelivery.reportKey] = report
        _ = try await container.publicCloudDatabase.save(record)
    }

    func delete(id: String) async throws {
        do {
            _ = try await container.publicCloudDatabase.deleteRecord(withID: CKRecord.ID(recordName: id))
        } catch let error as CKError where error.code == .unknownItem {
            return
        }
    }
}

@Observable @MainActor
final class PlayStatsSender {

    enum Status: Equatable {
        case idle, working, deleted
        case sent(reference: String)
        case failed(String)
    }

    static let signInMessage = "Sign in to iCloud in the Settings app, then try again."
    static let sendFailedMessage = "The report may not have been sent. Check your connection and try again."
    static let deleteFailedMessage = "Some reports couldn't be deleted. Check your connection and iCloud sign-in, then try again."
    private static let idsKey = "playStatsSentReportIDs"

    /// The one sender the app uses. Sends and deletes outlive the screen that
    /// started them, and `.working` only keeps them apart if every visit to the
    /// screen shares it: a second sender could overwrite the reference list and
    /// leave a report the player can no longer delete.
    static let shared = PlayStatsSender()

    private(set) var status: Status = .idle
    /// Reference numbers of reports this device sent. Kept in `UserDefaults`,
    /// not the game save, so resetting a game cannot strand a sent report.
    private(set) var sentIDs: [String]
    let isEnabled: Bool

    private let store: PlayStatsStore
    private let defaults: UserDefaults

    init(store: PlayStatsStore = CloudKitPlayStatsStore(),
         isEnabled: Bool = PlayStatsDelivery.isEnabled,
         defaults: UserDefaults = .standard) {
        self.store = store
        self.isEnabled = isEnabled
        self.defaults = defaults
        sentIDs = defaults.stringArray(forKey: Self.idsKey) ?? []
    }

    /// Clears the last result when the screen opens again. Work still running
    /// keeps its status.
    func beginVisit() {
        if status != .working { status = .idle }
    }

    func send(_ report: String) async {
        guard isEnabled, status != .working else { return }
        status = .working
        guard await store.isAccountAvailable() else {
            status = .failed(Self.signInMessage)
            return
        }
        let id = UUID().uuidString
        // Remembered before uploading: a timed-out save may still have landed,
        // and the player must be able to delete it.
        remember(sentIDs + [id])
        do {
            try await store.save(id: id, report: report)
            status = .sent(reference: id)
        } catch {
            status = .failed(Self.sendFailedMessage)
        }
    }

    func deleteSentReports() async {
        guard isEnabled, status != .working else { return }
        status = .working
        for id in sentIDs {
            do {
                try await store.delete(id: id)
                remember(sentIDs.filter { $0 != id })
            } catch {
                // Kept in the list so the player can try again.
            }
        }
        status = sentIDs.isEmpty ? .deleted : .failed(Self.deleteFailedMessage)
    }

    private func remember(_ ids: [String]) {
        sentIDs = ids
        defaults.set(ids, forKey: Self.idsKey)
    }
}
