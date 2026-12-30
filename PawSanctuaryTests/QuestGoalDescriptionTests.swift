//
//  QuestGoalDescriptionTests.swift
//  PawSanctuaryTests
//
//  The words on a "merge N of a chain" quest card. Family names are already
//  plural, so the card must not add an "s" ("Merge 2 Caniness", seen on the
//  Simulator 30 Dec 2026).
//

import XCTest
@testable import PawSanctuary

@MainActor
final class QuestGoalDescriptionTests: XCTestCase {

    func testAnimalFamilyNamesAreNotPluralisedAgain() {
        for species in AnimalSpecies.allCases {
            let goal = QuestGoal.mergeInChain(ContentRegistry.animalChainID(species), count: 2)
            XCTAssertEqual(goal.description, "Merge 2 \(species.name)")
        }
    }

    func testSupplyChainsReadAsItems() {
        let expected: [(ChainID, String)] = [
            (ContentRegistry.groomingChainID, "Merge 3 Grooming items"),
            (ContentRegistry.foodChainID, "Merge 3 Food items"),
            (ContentRegistry.shelterChainID, "Merge 3 Shelter items"),
        ]
        for (chainID, text) in expected {
            XCTAssertEqual(QuestGoal.mergeInChain(chainID, count: 3).description, text)
        }
    }

    func testAnUnknownChainFallsBackToAnimals() {
        XCTAssertEqual(QuestGoal.mergeInChain("no_such_chain", count: 2).description, "Merge 2 animals")
        XCTAssertEqual(QuestGoal.mergeInChain("no_such_chain", count: 1).description, "Merge 1 animal")
    }
}
