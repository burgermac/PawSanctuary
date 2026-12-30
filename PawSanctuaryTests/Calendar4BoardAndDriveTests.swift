//
//  Calendar4BoardAndDriveTests.swift
//  PawSanctuaryTests
//
//  Phase 7 fourth calendar (specs/Spec_Phase7_Calendar4.md §4.5) — the
//  Parallel Board ("Second Chances") and Kibble Drive windows for
//  2027-06-01 → 2027-08-30.
//
//  Every date here is injected and fixed. Nothing reads Date(): lifecycle
//  tests that depend on wall-clock time rot the moment the window they relied
//  on closes (TODO.md's resolved test-rot entry). Day arithmetic uses a UTC
//  calendar, matching how the registries parse their ISO dates.
//

import XCTest
@testable import PawSanctuary

@MainActor
final class Calendar4BoardAndDriveTests: XCTestCase {

    private func date(_ iso: String) -> Date {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f.date(from: iso)!
    }

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func days(from a: Date, to b: Date) -> Int? {
        utc.dateComponents([.day], from: a, to: b).day
    }

    override func setUp() {
        super.setUp()
        GameStore.clear()
    }

    override func tearDown() {
        GameStore.clear()
        super.tearDown()
    }

    // MARK: Parallel Board

    /// §2.5: each new instance starts exactly 7 days into its paired season.
    func testEachNewSecondChancesStartsSevenDaysIntoItsSeason() throws {
        let pairs = [
            "second_chances_20270608": "sanctuary_circle_s10_20270601",
            "second_chances_20270708": "sanctuary_circle_s11_20270701",
            "second_chances_20270807": "sanctuary_circle_s12_20270731",
        ]
        for (eventID, seasonID) in pairs {
            let event = try XCTUnwrap(ParallelBoardEventRegistry.allEvents.first { $0.id == eventID },
                                      "missing \(eventID)")
            let season = try XCTUnwrap(EventRegistry.allEvents.first { $0.id == seasonID },
                                       "missing \(seasonID)")
            XCTAssertEqual(days(from: season.startDate, to: event.startDate), 7,
                           "\(eventID) must start 7 days into \(seasonID)")
            XCTAssertEqual(days(from: event.startDate, to: event.endDate), 3, "\(eventID) runs 3 days")
            XCTAssertEqual(event.name, "Second Chances")
            XCTAssertEqual(event.icon, "arrow.triangle.2.circlepath")
            XCTAssertEqual(event.chainID, ContentRegistry.parallelBoardSecondChancesChainID)
        }
    }

    /// §2.5: exact dates, so a re-dating shows up.
    func testNewSecondChancesHaveTheSpecifiedDates() throws {
        let expected = [
            ("second_chances_20270608", "2027-06-08", "2027-06-11"),
            ("second_chances_20270708", "2027-07-08", "2027-07-11"),
            ("second_chances_20270807", "2027-08-07", "2027-08-10"),
        ]
        for (id, start, end) in expected {
            let event = try XCTUnwrap(ParallelBoardEventRegistry.allEvents.first { $0.id == id }, "missing \(id)")
            XCTAssertEqual(event.startDate, date(start), "\(id) start")
            XCTAssertEqual(event.endDate, date(end), "\(id) end")
        }
    }

    /// §2.8: reward-curve reuse, not new numbers — each new table is the
    /// Season 1 table verbatim (rewards included, not just thresholds).
    func testEachNewSecondChancesTableEqualsTheSeasonOneTable() throws {
        let reference = try XCTUnwrap(ProgressTrackRegistry.tracks["second_chances_20260911"])
        for id in ["second_chances_20270608", "second_chances_20270708", "second_chances_20270807"] {
            let table = try XCTUnwrap(ProgressTrackRegistry.tracks[id], "\(id) is missing its progress track")
            XCTAssertEqual(table, reference, "\(id) must copy the 8-milestone table verbatim")
        }
    }

    /// §2.5: the 05-12 → 06-08 dark period is by design (one instance per
    /// season) and gets no window.
    func testTheGapBeforeTheFirstNewSecondChancesHasNoWindow() {
        XCTAssertNil(ParallelBoardEventRegistry.activeEvent(at: date("2027-05-20")))
        XCTAssertNil(ParallelBoardEventRegistry.activeEvent(at: date("2027-06-01")),
                     "S10's first day — the Parallel Board opens 7 days in")
        XCTAssertNil(ParallelBoardEventRegistry.activeEvent(at: date("2027-06-07")),
                     "the day before the S10 instance opens")
        XCTAssertEqual(ParallelBoardEventRegistry.activeEvent(at: date("2027-06-08"))?.id,
                       "second_chances_20270608", "opens on its start day")
    }

    // MARK: Kibble Drive

    /// §2.6: 28-day spacing kept unchanged, counted from the last Calendar 3
    /// Drive.
    func testEachNewDriveStartsExactlyTwentyEightDaysAfterThePreviousOne() throws {
        let chain = [
            "kibble_drive_20270521",
            "kibble_drive_20270618",
            "kibble_drive_20270716",
            "kibble_drive_20270813",
        ]
        let events = try chain.map { id in
            try XCTUnwrap(KibbleDriveRegistry.allEvents.first { $0.id == id }, "missing \(id)")
        }
        for (a, b) in zip(events, events.dropFirst()) {
            XCTAssertEqual(days(from: a.startDate, to: b.startDate), 28,
                           "\(b.id) must start 28 days after \(a.id)")
            XCTAssertEqual(days(from: b.startDate, to: b.endDate), 3, "\(b.id) runs 3 days")
            XCTAssertEqual(b.name, "Kibble Drive")
            XCTAssertEqual(b.icon, "shippingbox.fill")
        }
        XCTAssertEqual(events[1].startDate, date("2027-06-18"))
        XCTAssertEqual(events[2].startDate, date("2027-07-16"))
        XCTAssertEqual(events[3].startDate, date("2027-08-13"))
        XCTAssertEqual(events[3].endDate, date("2027-08-16"))
    }

    /// The 05-24 → 06-18 dark period (25 days, 28 − 3) gets no Drive.
    func testNoDriveWindowOpensBetweenMayTwentyFourthAndJuneEighteenth() {
        let gapStart = date("2027-05-24")
        let gapEnd = date("2027-06-18")
        let opening = KibbleDriveRegistry.allEvents.filter { $0.startDate >= gapStart && $0.startDate < gapEnd }
        XCTAssertEqual(opening.map(\.id), [], "no Drive may open inside the 05-24 → 06-18 gap")

        var day = gapStart
        var sampled = 0
        while day < gapEnd {
            XCTAssertNil(KibbleDriveRegistry.activeEvent(at: day), "no Drive should be active on \(day)")
            sampled += 1
            day = utc.date(byAdding: .day, value: 1, to: day)!
        }
        XCTAssertEqual(sampled, 25)
        XCTAssertEqual(KibbleDriveRegistry.activeEvent(at: gapEnd)?.id, "kibble_drive_20270618")
    }

    // MARK: Lifecycle at injected dates

    /// 2027-06-09: inside `second_chances_20270608`; the 05-21 Drive ended
    /// 05-24 and the next opens 06-18.
    func testLifecycleOnJuneNinthCreatesTheParallelBoardAndNoDrive() throws {
        let vm = MergeBoardViewModel()
        vm.checkEventLifecycle(at: date("2027-06-09"))

        let coordinator = try XCTUnwrap(vm.activeParallelBoardEvent, "a Second Chances window is open")
        XCTAssertEqual(coordinator.eventID, "second_chances_20270608")
        XCTAssertNil(vm.kibbleDrive, "no Drive window is open on 06-09")
    }

    /// 2027-06-19: inside `kibble_drive_20270618`; the S10 Second Chances
    /// ended 06-11.
    func testLifecycleOnJuneNineteenthCreatesTheDriveAndNoParallelBoard() throws {
        let vm = MergeBoardViewModel()
        vm.checkEventLifecycle(at: date("2027-06-19"))

        let drive = try XCTUnwrap(vm.kibbleDrive, "a Drive window is open")
        XCTAssertEqual(drive.eventID, "kibble_drive_20270618")
        XCTAssertEqual(drive.points, 0, "a new Drive starts empty")
        XCTAssertNil(vm.activeParallelBoardEvent, "no Second Chances window is open on 06-19")
    }
}
