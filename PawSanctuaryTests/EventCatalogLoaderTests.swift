//
//  EventCatalogLoaderTests.swift
//  PawSanctuaryTests
//
//  Remote event data, task 7.2.5 (specs/Spec_RemoteEventData.md §5.2, §5.4):
//  the cached event file read once at launch, and the save's pins read before
//  the view model exists. No test touches a network or the real cache: the
//  cache is passed in as bytes, or read from a temporary folder.
//

import XCTest
@testable import PawSanctuary

@MainActor
final class EventCatalogLoaderTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        GameStore.clear()
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("EventCatalogLoaderTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        GameStore.clear()
        try? FileManager.default.removeItem(at: folder)
    }

    private func date(_ iso: String) -> Date {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f.date(from: iso)!
    }

    /// Long after every compiled window, so a file Drive added here clashes
    /// with nothing.
    private let newDriveID = "kibble_drive_20300104"

    private func file(schemaVersion: Int = 1, revision: Int = 1, minAppBuild: Int = 0,
                      driveID: String? = nil) -> Data {
        let json = """
        {"schemaVersion": \(schemaVersion), "revision": \(revision), "minAppBuild": \(minAppBuild),
         "events": [{"id": "\(driveID ?? newDriveID)", "kind": "kibbleDrive", "name": "Kibble Drive",
                     "icon": "shippingbox.fill",
                     "start": "2030-01-04T00:00:00Z", "end": "2030-01-07T00:00:00Z"}]}
        """
        return Data(json.utf8)
    }

    private func load(_ data: Data?, pins: [String: EventPin] = [:],
                      appBuild: Int = 1, compiledRevision: Int = 0) -> EventCatalogLoad {
        EventCatalogLoader.load(cacheData: data, pins: pins, now: date("2029-12-01"),
                                appBuild: appBuild, compiledRevision: compiledRevision)
    }

    private func assertCompiled(_ catalog: EventCatalog,
                                file: StaticString = #filePath, line: UInt = #line) {
        let compiled = EventCatalog.compiled
        XCTAssertEqual(catalog.windows, compiled.windows, file: file, line: line)
        XCTAssertEqual(catalog.tracks, compiled.tracks, file: file, line: line)
        XCTAssertEqual(catalog.events.map(\.name), compiled.events.map(\.name), file: file, line: line)
    }

    private func hasDrive(_ id: String, in catalog: EventCatalog) -> Bool {
        catalog.kibbleDriveEvents.contains { $0.id == id }
    }

    // MARK: A good file

    func testAValidNewerFileIsMergedOverTheCompiledCalendar() {
        let result = load(file())

        XCTAssertEqual(result.outcome, .usedFile(revision: 1))
        XCTAssertTrue(hasDrive(newDriveID, in: result.catalog))
        XCTAssertEqual(result.catalog.kibbleDriveEvents.count,
                       EventCatalog.compiled.kibbleDriveEvents.count + 1)
    }

    // MARK: Fallback (§5.2): each yields the compiled calendar

    func testAMissingFileGivesTheCompiledCalendar() {
        let result = load(nil)

        XCTAssertEqual(result.outcome, .noFile)
        assertCompiled(result.catalog)
    }

    func testACorruptFileGivesTheCompiledCalendar() {
        let truncated = file().prefix(60)
        for data in [Data(truncated), Data("not json".utf8), Data()] {
            let result = load(data)

            guard case .rejected(let rejection) = result.outcome else {
                return XCTFail("expected a rejection, got \(result.outcome)")
            }
            XCTAssertEqual(rejection.rule, .v1)
            assertCompiled(result.catalog)
        }
    }

    func testAHigherSchemaVersionGivesTheCompiledCalendar() {
        let result = load(file(schemaVersion: 2))

        guard case .rejected(let rejection) = result.outcome else {
            return XCTFail("expected a rejection, got \(result.outcome)")
        }
        XCTAssertEqual(rejection.rule, .v1)
        assertCompiled(result.catalog)
    }

    func testARevisionNotAboveTheCompiledOneIsIgnored() {
        for revision in [4, 5] {
            let result = load(file(revision: revision), compiledRevision: 5)

            XCTAssertEqual(result.outcome, .notNewer(revision: revision))
            assertCompiled(result.catalog)
        }
        XCTAssertEqual(load(file(revision: 6), compiledRevision: 5).outcome, .usedFile(revision: 6))
    }

    func testAFileThatNeedsANewerBuildIsIgnored() {
        let result = load(file(minAppBuild: 8), appBuild: 7)

        XCTAssertEqual(result.outcome, .needsNewerBuild(minAppBuild: 8))
        assertCompiled(result.catalog)
        XCTAssertEqual(load(file(minAppBuild: 8), appBuild: 8).outcome, .usedFile(revision: 1))
    }

    /// V8 can fail only after pins are applied: a pinned Drive the file does
    /// not mention overlaps the one the file adds.
    func testAFileThatClashesWithAPinIsDroppedAndThePinStays() {
        let pinned = EventPin(id: "kibble_drive_20300105", kind: .kibbleDrive,
                              start: date("2030-01-05"), end: date("2030-01-08"), track: nil)

        let result = load(file(), pins: [pinned.id: pinned])

        guard case .rejected(let rejection) = result.outcome else {
            return XCTFail("expected a rejection, got \(result.outcome)")
        }
        XCTAssertEqual(rejection.rule, .v8)
        XCTAssertFalse(hasDrive(newDriveID, in: result.catalog))
        XCTAssertTrue(hasDrive(pinned.id, in: result.catalog))
    }

    // MARK: Pins apply with or without a file

    func testAPinAppliesWhenThereIsNoFile() {
        let pinned = EventPin(id: "kibble_drive_20300104", kind: .kibbleDrive,
                              start: date("2030-01-04"), end: date("2030-01-07"), track: nil)

        for data in [nil, Data("not json".utf8), file(revision: 1)] {
            let result = load(data, pins: [pinned.id: pinned], compiledRevision: 1)

            XCTAssertTrue(hasDrive(pinned.id, in: result.catalog), "\(result.outcome)")
        }
    }

    // MARK: Reading the cache

    func testReadingAMissingCacheGivesNothing() {
        XCTAssertNil(EventCatalogLoader.readCache(at: folder.appendingPathComponent("eventCatalog.json")))
    }

    func testReadingTheCacheReturnsItsBytes() throws {
        let url = folder.appendingPathComponent("eventCatalog.json")
        try file().write(to: url)

        XCTAssertEqual(EventCatalogLoader.readCache(at: url), file())
    }

    func testAnOversizeCacheIsRejectedWithoutBeingReadWhole() throws {
        let url = folder.appendingPathComponent("eventCatalog.json")
        try Data(repeating: 0x20, count: remoteEventFileMaxBytes * 3).write(to: url)

        let data = try XCTUnwrap(EventCatalogLoader.readCache(at: url))

        XCTAssertEqual(data.count, remoteEventFileMaxBytes + 1)
        guard case .rejected(let rejection) = load(data).outcome else {
            return XCTFail("an oversize file must be rejected")
        }
        XCTAssertEqual(rejection.rule, .v1)
    }

    func testTheCacheSitsBesideTheSaveAndUnderTestsInTheSandbox() {
        let url = GameStore.eventCatalogCacheURL

        XCTAssertEqual(url.lastPathComponent, "eventCatalog.json")
        XCTAssertEqual(url.deletingLastPathComponent(), GameStore.mainFileURL.deletingLastPathComponent())
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "TestSandbox")
    }

    func testAppBuildNumber() {
        XCTAssertEqual(EventCatalogLoader.buildNumber(from: "42"), 42)
        XCTAssertEqual(EventCatalogLoader.buildNumber(from: nil), 0)
        XCTAssertEqual(EventCatalogLoader.buildNumber(from: ""), 0)
        XCTAssertEqual(EventCatalogLoader.buildNumber(from: "1.2.3"), 0)
    }

    // MARK: Installing

    func testTheTestHostInstallsNothing() {
        EventCatalogLoader.installAtLaunch()

        XCTAssertFalse(EventCatalog.isInstalled)
        assertCompiled(EventCatalog.effective)
    }

    /// Uses its own slot, so the process-wide catalog every other suite reads
    /// is never changed.
    func testACatalogCanBeInstalledOnlyOnce() {
        let slot = EventCatalogSlot()
        XCTAssertNil(slot.value)
        let first = load(file()).catalog

        XCTAssertTrue(slot.install(first))
        XCTAssertFalse(slot.install(.compiled))

        XCTAssertEqual(slot.value?.windows, first.windows)
    }

    // MARK: The launch wiring

    /// What `installAtLaunch` does outside tests, with its own slot as the
    /// destination: pins come from the save, the file from the cache path.
    private func launch(cacheURL: URL, bundleVersion: String? = "1")
        -> (outcome: EventCatalogLoadOutcome, installed: EventCatalog?) {
        let slot = EventCatalogSlot()
        let outcome = EventCatalogLoader.loadAndInstall(
            cacheURL: cacheURL, bundleVersion: bundleVersion, now: date("2029-12-01")
        ) { slot.install($0) }
        return (outcome, slot.value)
    }

    private let pinnedDriveID = "kibble_drive_20300201"

    private func saveAPinnedDrive() throws {
        var saved = try state(withPin: pinnedDriveID)
        saved.eventPins = [pinnedDriveID: EventPin(id: pinnedDriveID, kind: .kibbleDrive,
                                                   start: date("2030-02-01"),
                                                   end: date("2030-02-04"), track: nil)]
        GameStore.saveNow(saved, sequence: 1)
    }

    func testLaunchInstallsTheCachedFileAndTheSavesPins() throws {
        try saveAPinnedDrive()
        let url = folder.appendingPathComponent("eventCatalog.json")
        try file().write(to: url)

        let result = launch(cacheURL: url)

        XCTAssertEqual(result.outcome, .usedFile(revision: 1))
        let installed = try XCTUnwrap(result.installed)
        XCTAssertTrue(hasDrive(newDriveID, in: installed))
        XCTAssertTrue(hasDrive(pinnedDriveID, in: installed))
    }

    func testLaunchWithoutACachedFileStillInstallsTheSavesPins() throws {
        try saveAPinnedDrive()

        let result = launch(cacheURL: folder.appendingPathComponent("eventCatalog.json"))

        XCTAssertEqual(result.outcome, .noFile)
        let installed = try XCTUnwrap(result.installed)
        XCTAssertTrue(hasDrive(pinnedDriveID, in: installed))
        XCTAssertFalse(hasDrive(newDriveID, in: installed))
    }

    func testLaunchComparesTheFileAgainstTheBundleVersion() throws {
        let url = folder.appendingPathComponent("eventCatalog.json")
        try file(minAppBuild: 8).write(to: url)

        XCTAssertEqual(launch(cacheURL: url, bundleVersion: "7").outcome,
                       .needsNewerBuild(minAppBuild: 8))
        XCTAssertEqual(launch(cacheURL: url, bundleVersion: nil).outcome,
                       .needsNewerBuild(minAppBuild: 8))
        XCTAssertEqual(launch(cacheURL: url, bundleVersion: "8").outcome,
                       .usedFile(revision: 1))
    }

    // MARK: Pins read before the view model exists

    /// A fresh game's save with one pin in it. Leaves the store empty.
    private func state(withPin id: String) throws -> GameState {
        MergeBoardViewModel().persistNow()
        var state = try XCTUnwrap(GameStore.load())
        GameStore.clear()
        state.eventPins = [id: EventPin(id: id, kind: .kibbleDrive,
                                        start: date("2030-01-04"), end: date("2030-01-07"), track: nil)]
        return state
    }

    func testNoSaveHasNoPins() {
        XCTAssertEqual(GameStore.peekEventPins(), [:])
        XCTAssertFalse(FileManager.default.fileExists(atPath: GameStore.mainFileURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: GameStore.backupFileURL.path))
    }

    func testPinsAreReadFromTheSave() throws {
        GameStore.saveNow(try state(withPin: "kibble_drive_20300104"), sequence: 1)

        XCTAssertEqual(Array(GameStore.peekEventPins().keys), ["kibble_drive_20300104"])
    }

    func testReadingPinsWritesNothing() throws {
        GameStore.saveNow(try state(withPin: "kibble_drive_20300104"), sequence: 1)
        // A backup that differs from the main file: `load()` would overwrite it.
        let marker = Data("untouched".utf8)
        try marker.write(to: GameStore.backupFileURL)
        let main = try Data(contentsOf: GameStore.mainFileURL)

        _ = GameStore.peekEventPins()

        XCTAssertEqual(try Data(contentsOf: GameStore.mainFileURL), main)
        XCTAssertEqual(try Data(contentsOf: GameStore.backupFileURL), marker)
    }

    func testPinsComeFromTheBackupWhenTheMainFileIsCorrupt() throws {
        GameStore.saveNow(try state(withPin: "kibble_drive_20300104"), sequence: 1)
        let corrupt = Data("{ broken".utf8)
        try corrupt.write(to: GameStore.mainFileURL)

        XCTAssertEqual(Array(GameStore.peekEventPins().keys), ["kibble_drive_20300104"])
        // Recovery stays `load()`'s job.
        XCTAssertEqual(try Data(contentsOf: GameStore.mainFileURL), corrupt)
    }

    /// A save from before pins existed has none, and is left for `load()` to
    /// migrate.
    func testAnOlderSaveHasNoPinsAndIsNotRewritten() throws {
        GameStore.saveNow(try state(withPin: "kibble_drive_20300104"), sequence: 1)
        let data = try Data(contentsOf: GameStore.mainFileURL)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["version"] = 49
        json["eventPins"] = nil
        let old = try JSONSerialization.data(withJSONObject: json)
        try old.write(to: GameStore.mainFileURL)

        XCTAssertEqual(GameStore.peekEventPins(), [:])
        XCTAssertEqual(try Data(contentsOf: GameStore.mainFileURL), old)
    }
}
