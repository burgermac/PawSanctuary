//
//  KibbleDriveQuestClaimTests.swift
//  PawSanctuaryTests
//
//  Kibble Drive (specs/Spec_KibbleDrive_Draft.md) §6h step 4: claiming a quest
//  while a Drive is running credits the same points to the Drive and to the
//  weekly Care Points bar. Goes through `claimQuest(id:)`, the call the quest
//  sheet makes, at every difficulty.
//
//  Dates are fixed registry dates, never Date().
//

import XCTest
@testable import PawSanctuary

@MainActor
final class KibbleDriveQuestClaimTests: XCTestCase {

    private func date(_ iso: String) -> Date {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f.date(from: iso)!
    }

    override func setUp() {
        super.setUp()
        GameStore.clear()
    }

    override func tearDown() {
        GameStore.clear()
        super.tearDown()
    }

    func testClaimingAQuestAddsItsPointsToTheRunningDriveAndTheWeeklyBar() throws {
        let expected: [(QuestDifficulty, Int)] = [(.easy, 8), (.medium, 15), (.hard, 30)]
        let vm = MergeBoardViewModel()
        vm.checkEventLifecycle(at: date("2026-09-12"))
        vm.setupQuestsPublic()

        for (difficulty, points) in expected {
            var quest = try XCTUnwrap(vm.quests.activeQuests.first)
            quest.difficulty = difficulty
            quest.progress = quest.goal.targetCount
            vm.quests.activeQuests[0] = quest
            let drive = try XCTUnwrap(vm.kibbleDrive, "a Drive window is open").points
            let weekly = vm.carePointsThisWeek

            vm.claimQuest(id: quest.id)

            XCTAssertEqual(vm.kibbleDrive?.points, drive + points, "Drive, \(difficulty)")
            XCTAssertEqual(vm.carePointsThisWeek, weekly + points, "weekly bar, \(difficulty)")
        }
    }
}
