//
//  EventCatalogToolTests.swift
//  PawSanctuaryTests
//
//  Task 7.2.7: the export → validate round trip, and the two entry points
//  `scripts/eventcatalog.swift` runs to reach the app's own code. Those two
//  are skipped unless the script sets their environment variables.
//

import SwiftUI
import XCTest
@testable import PawSanctuary

final class EventCatalogToolTests: XCTestCase {

    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    private func exportedData(revision: Int = 1) throws -> Data {
        try RemoteEventExport.data(for: RemoteEventExport.compiledCalendarFile(revision: revision))
    }

    private func load(_ data: Data, now: Date = Date(timeIntervalSince1970: 0),
                      appBuild: Int = 0) -> EventCatalogLoad {
        EventCatalogLoader.load(cacheData: data, pins: [:], now: now, appBuild: appBuild)
    }

    func testTheExportIsAcceptedByTheLoader() throws {
        let data = try exportedData()
        XCTAssertLessThanOrEqual(data.count, remoteEventFileMaxBytes)
        XCTAssertEqual(load(data).outcome, .usedFile(revision: 1))
    }

    func testLoadingTheExportChangesNothingAboutTheCalendar() throws {
        let compiled = EventCatalog.compiled
        let merged = load(try exportedData()).catalog

        XCTAssertEqual(merged.tracks, compiled.tracks)
        XCTAssertEqual(merged.windows.sorted { $0.id < $1.id }, compiled.windows.sorted { $0.id < $1.id })

        let events = Dictionary(merged.events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(events.count, compiled.events.count)
        for original in compiled.events {
            let event = try XCTUnwrap(events[original.id], original.id)
            XCTAssertEqual(event.name, original.name, original.id)
            XCTAssertEqual(event.tagline, original.tagline, original.id)
            XCTAssertEqual(event.icon, original.icon, original.id)
            XCTAssertEqual(event.priority, original.priority, original.id)
            XCTAssertEqual(event.minLevel, original.minLevel, original.id)
            XCTAssertEqual(RemoteEventExport.hex(event.accentColor),
                           RemoteEventExport.hex(original.accentColor), original.id)
            XCTAssertEqual(event.gradientColors.map(RemoteEventExport.hex),
                           original.gradientColors.map(RemoteEventExport.hex), original.id)
        }
        XCTAssertEqual(Set(merged.parallelBoardEvents.map { "\($0.id)|\($0.name)|\($0.icon)|\($0.chainID)" }),
                       Set(compiled.parallelBoardEvents.map { "\($0.id)|\($0.name)|\($0.icon)|\($0.chainID)" }))
        XCTAssertEqual(Set(merged.kibbleDriveEvents.map { "\($0.id)|\($0.name)|\($0.icon)" }),
                       Set(compiled.kibbleDriveEvents.map { "\($0.id)|\($0.name)|\($0.icon)" }))
    }

    func testTheExportIsTheSameBytesEveryTime() throws {
        XCTAssertEqual(try exportedData(), try exportedData())
    }

    // MARK: - What `validate` tells the author

    /// Writes the exported bytes only when the app would accept them.
    private func writeExport(_ data: Data, revision: Int, to url: URL) throws {
        let outcome = load(data).outcome
        guard outcome == .usedFile(revision: revision) else {
            XCTFail("EVENT FILE REJECTED: the export was not accepted: \(outcome)")
            return
        }
        try data.write(to: url, options: .atomic)
    }

    /// The script reports the export as failed, so no file may be left that
    /// could be signed and published.
    func testARejectedExportIsNotWritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try exportedData(revision: 0)

        try XCTExpectFailure("a revision of 0 is rejected") {
            try writeExport(data, revision: 0, to: url)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    /// Everything wrong with a file about to be published at `now`; empty
    /// when it is good.
    private func authoringProblems(_ data: Data, now: Date) -> [String] {
        // Judged as the newest build would: `minAppBuild` says who reads the
        // file, not whether it is a good one.
        let beforeAnyStart = load(data, appBuild: .max).outcome
        guard case .usedFile = beforeAnyStart else { return ["\(beforeAnyStart)"] }

        var problems: [String] = []
        // A device keeps events that have started, so the same file can be
        // good before they start and rejected after.
        let today = load(data, now: now, appBuild: .max).outcome
        if case .rejected = today {
            problems.append("a device with events already running: \(today)")
        }
        if case .success(let file) = RemoteEventFileValidator.validate(data, baseline: EventCatalog.compiled.windows) {
            problems += file.skippedUnknownKindIDs.map {
                "\($0) has an unknown kind, so the app would skip it"
            }
        }
        return problems
    }

    /// A drive from the exported calendar, and the moment just after it began.
    private func startedDrive(in file: RemoteEventFile) throws -> (RemoteEventEntry, Date) {
        let compiled = try XCTUnwrap(EventCatalog.compiled.kibbleDriveEvents.first)
        let entry = try XCTUnwrap(file.events.first { $0.id == compiled.id })
        return (entry, compiled.startDate.addingTimeInterval(3_600))
    }

    func testTheExportHasNoProblems() throws {
        let (_, now) = try startedDrive(in: RemoteEventExport.compiledCalendarFile(revision: 1))
        XCTAssertEqual(authoringProblems(try exportedData(), now: now), [])
    }

    /// The loader skips an unknown kind, so a typing mistake would otherwise
    /// publish a file with that event missing.
    func testAnUnknownKindIsReportedToTheAuthor() throws {
        var file = RemoteEventExport.compiledCalendarFile(revision: 1)
        let (drive, now) = try startedDrive(in: file)
        var typo = drive
        typo.id = "kibble_drive_typo"
        typo.kind = "kibbledrive"
        file.events.append(typo)

        let problems = authoringProblems(try RemoteEventExport.data(for: file), now: now)
        XCTAssertEqual(problems.count, 1, "\(problems)")
        XCTAssertTrue(problems.first?.contains("kibble_drive_typo") == true, "\(problems)")
    }

    /// A device keeps a started event that a file cancels, so a replacement
    /// at the same time makes the device reject the whole file.
    func testReplacingAStartedEventIsReportedToTheAuthor() throws {
        var file = RemoteEventExport.compiledCalendarFile(revision: 1)
        let (drive, now) = try startedDrive(in: file)
        var replacement = drive
        replacement.id = "kibble_drive_replacement"
        file.events.removeAll { $0.id == drive.id }
        file.events.append(RemoteEventEntry(id: drive.id, cancelled: true))
        file.events.append(replacement)
        let data = try RemoteEventExport.data(for: file)

        XCTAssertEqual(authoringProblems(data, now: Date(timeIntervalSince1970: 0)), [],
                       "before it starts, replacing it is fine")
        let problems = authoringProblems(data, now: now)
        XCTAssertEqual(problems.count, 1, "\(problems)")
        XCTAssertTrue(problems.first?.contains("kibble_drive_replacement") == true, "\(problems)")
    }

    /// A file meant only for newer builds is still a good file.
    func testAFileForANewerBuildIsNotAProblem() throws {
        var file = RemoteEventExport.compiledCalendarFile(revision: 1)
        let (_, now) = try startedDrive(in: file)
        file.minAppBuild = 7
        XCTAssertEqual(authoringProblems(try RemoteEventExport.data(for: file), now: now), [])
    }

    /// Its rules are still checked, not skipped because of the build.
    func testAFileForANewerBuildIsStillChecked() throws {
        var file = RemoteEventExport.compiledCalendarFile(revision: 1)
        let (drive, now) = try startedDrive(in: file)
        var replacement = drive
        replacement.id = "kibble_drive_replacement"
        file.events.removeAll { $0.id == drive.id }
        file.events.append(RemoteEventEntry(id: drive.id, cancelled: true))
        file.events.append(replacement)
        file.minAppBuild = 7

        let problems = authoringProblems(try RemoteEventExport.data(for: file), now: now)
        XCTAssertEqual(problems.count, 1, "\(problems)")
        XCTAssertTrue(problems.first?.contains("kibble_drive_replacement") == true, "\(problems)")
    }

    func testATranslucentColourKeepsItsOpacity() throws {
        let half = RemoteEventExport.hex(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.5))
        XCTAssertEqual(half, "#FF000080")
        XCTAssertEqual(try XCTUnwrap(RemoteRGBA(hex: half)).alpha, 0.5, accuracy: 0.01)
        XCTAssertEqual(RemoteEventExport.hex(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)), "#FF0000")
    }

    // MARK: - Entry points for scripts/eventcatalog.swift

    func testScriptExport() throws {
        guard let path = environment["EVENT_CATALOG_EXPORT"] else {
            throw XCTSkip("run by scripts/eventcatalog.swift export")
        }
        let revision = try XCTUnwrap(Int(environment["EVENT_CATALOG_REVISION"] ?? "1"), "revision is not a number")
        let data = try exportedData(revision: revision)
        try writeExport(data, revision: revision, to: URL(fileURLWithPath: path))
    }

    func testScriptValidate() throws {
        guard let path = environment["EVENT_CATALOG_VALIDATE"] else {
            throw XCTSkip("run by scripts/eventcatalog.swift validate")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        for problem in authoringProblems(data, now: Date()) {
            XCTFail("EVENT FILE REJECTED: \(problem)")
        }
    }
}
