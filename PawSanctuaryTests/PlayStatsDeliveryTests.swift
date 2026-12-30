//
//  PlayStatsDeliveryTests.swift
//  PawSanctuaryTests
//
//  Sending and deleting play stats reports, against a fake store. No test
//  touches CloudKit.
//

import XCTest
@testable import PawSanctuary

private actor FakeStore: PlayStatsStore {
    var accountAvailable = true
    var saved: [String: String] = [:]
    var saveError: Error?
    var undeletable: Set<String> = []
    private var holdsDeletes = false
    private var heldDelete: CheckedContinuation<Void, Never>?

    func isAccountAvailable() async -> Bool { accountAvailable }
    func save(id: String, report: String) async throws {
        if let saveError { throw saveError }
        saved[id] = report
    }
    func delete(id: String) async throws {
        if holdsDeletes {
            await withCheckedContinuation { heldDelete = $0 }
        }
        if undeletable.contains(id) { throw URLError(.notConnectedToInternet) }
        saved[id] = nil
    }
    func signOut() { accountAvailable = false }
    func failSaves() { saveError = URLError(.timedOut) }
    func blockDelete(_ id: String) { undeletable = [id] }
    func unblock() { undeletable = [] }
    func holdDeletes() { holdsDeletes = true }
    var isHoldingADelete: Bool { heldDelete != nil }
    func releaseDeletes() {
        holdsDeletes = false
        heldDelete?.resume()
        heldDelete = nil
    }
}

@MainActor
final class PlayStatsSenderTests: XCTestCase {

    /// Emptied on first use. XCTest makes a new instance for every test, so no
    /// test sees another's references. (Not in `setUp`, which isn't main-actor.)
    private lazy var defaults: UserDefaults = {
        let suite = "PlayStatsSenderTests"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }()

    private func sender(_ store: FakeStore, enabled: Bool = true) -> PlayStatsSender {
        PlayStatsSender(store: store, isEnabled: enabled, defaults: defaults)
    }

    /// Sending stays off until the iCloud capability exists and the CloudKit
    /// permissions are locked down. Turning it on is a deliberate edit that
    /// must update this test (see docs/privacy/cloudkit-setup.md).
    func testSendingShipsSwitchedOff() {
        XCTAssertFalse(PlayStatsDelivery.isEnabled)
    }

    func testDisabledSenderNeverTouchesTheStore() async {
        let store = FakeStore()
        let s = sender(store, enabled: false)
        await s.send("report")
        let saved = await store.saved
        XCTAssertTrue(saved.isEmpty)
        XCTAssertTrue(s.sentIDs.isEmpty)
    }

    func testSendUploadsExactlyTheReportShownAndRemembersItsReference() async {
        let store = FakeStore()
        let s = sender(store)
        await s.send("the exact text")
        let saved = await store.saved
        XCTAssertEqual(Array(saved.values), ["the exact text"])
        XCTAssertEqual(s.sentIDs, Array(saved.keys))
        XCTAssertEqual(s.status, .sent(reference: s.sentIDs[0]))
    }

    func testSentReferencesSurviveANewSender() async {
        let store = FakeStore()
        let first = sender(store)
        await first.send("report")
        XCTAssertEqual(sender(store).sentIDs, first.sentIDs)
    }

    func testSignedOutOfICloudSendsNothing() async {
        let store = FakeStore()
        await store.signOut()
        let s = sender(store)
        await s.send("report")
        XCTAssertEqual(s.status, .failed(PlayStatsSender.signInMessage))
        XCTAssertTrue(s.sentIDs.isEmpty)
    }

    /// A timed-out upload may still have reached the server, so the reference
    /// is kept: otherwise the player could never delete that record.
    func testFailedUploadKeepsTheReferenceSoItCanStillBeDeleted() async {
        let store = FakeStore()
        await store.failSaves()
        let s = sender(store)
        await s.send("report")
        XCTAssertEqual(s.status, .failed(PlayStatsSender.sendFailedMessage))
        XCTAssertEqual(s.sentIDs.count, 1)
    }

    func testDeleteRemovesEveryReportThisDeviceSent() async {
        let store = FakeStore()
        let s = sender(store)
        await s.send("one")
        await s.send("two")
        await s.deleteSentReports()
        let saved = await store.saved
        XCTAssertTrue(saved.isEmpty)
        XCTAssertTrue(s.sentIDs.isEmpty)
        XCTAssertEqual(s.status, .deleted)
    }

    func testDeleteKeepsWhatItCouldNotRemove() async {
        let store = FakeStore()
        let s = sender(store)
        await s.send("one")
        await s.send("two")
        let stuck = s.sentIDs[0]
        await store.blockDelete(stuck)
        await s.deleteSentReports()
        XCTAssertEqual(s.sentIDs, [stuck])
        XCTAssertEqual(s.status, .failed(PlayStatsSender.deleteFailedMessage))

        await store.unblock()
        await s.deleteSentReports()
        XCTAssertTrue(s.sentIDs.isEmpty)
    }

    /// Leaving the screen mid-delete and sending again used to run on a second
    /// sender, whose new reference the delete then overwrote. Such a report
    /// could never be deleted from the app.
    func testSendingDuringADeleteCannotStrandAReport() async {
        let store = FakeStore()
        let s = sender(store)
        await s.send("one")
        await store.holdDeletes()
        let deleting = Task { await s.deleteSentReports() }
        while await !store.isHoldingADelete { await Task.yield() }

        s.beginVisit()
        XCTAssertEqual(s.status, .working)
        await s.send("two")

        await store.releaseDeletes()
        await deleting.value
        let saved = await store.saved
        XCTAssertEqual(Set(saved.keys), Set(s.sentIDs))
        XCTAssertTrue(saved.isEmpty)
        XCTAssertEqual(s.status, .deleted)
    }

    func testEveryVisitToTheScreenUsesTheSameSender() {
        XCTAssertTrue(SendPlayStatsView(report: "a").sender === SendPlayStatsView(report: "b").sender)
    }

    func testReopeningTheScreenClearsTheLastResultSoAnotherReportCanBeSent() async {
        let store = FakeStore()
        let s = sender(store)
        await s.send("one")
        s.beginVisit()
        XCTAssertEqual(s.status, .idle)
        await s.send("two")
        XCTAssertEqual(s.sentIDs.count, 2)
    }
}
