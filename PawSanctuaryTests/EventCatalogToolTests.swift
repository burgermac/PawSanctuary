//
//  EventCatalogToolTests.swift
//  PawSanctuaryTests
//
//  Task 7.2.7: the export → validate round trip, and the two entry points
//  `scripts/eventcatalog.swift` runs to reach the app's own code. Those two
//  are skipped unless the script sets their environment variables.
//

import XCTest
@testable import PawSanctuary

final class EventCatalogToolTests: XCTestCase {

    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    private func exportedData(revision: Int = 1) throws -> Data {
        try RemoteEventExport.data(for: RemoteEventExport.compiledCalendarFile(revision: revision))
    }

    private func load(_ data: Data) -> EventCatalogLoad {
        EventCatalogLoader.load(cacheData: data, pins: [:], now: Date(timeIntervalSince1970: 0), appBuild: 0)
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

    // MARK: - Entry points for scripts/eventcatalog.swift

    func testScriptExport() throws {
        guard let path = environment["EVENT_CATALOG_EXPORT"] else {
            throw XCTSkip("run by scripts/eventcatalog.swift export")
        }
        let revision = try XCTUnwrap(Int(environment["EVENT_CATALOG_REVISION"] ?? "1"), "revision is not a number")
        let data = try exportedData(revision: revision)
        XCTAssertEqual(load(data).outcome, .usedFile(revision: revision), "the exported file was not accepted")
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    func testScriptValidate() throws {
        guard let path = environment["EVENT_CATALOG_VALIDATE"] else {
            throw XCTSkip("run by scripts/eventcatalog.swift validate")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let outcome = load(data).outcome
        guard case .usedFile = outcome else {
            return XCTFail("EVENT FILE REJECTED: \(outcome)")
        }
    }
}
