//
//  PlayStatsShareTests.swift
//  PawSanctuaryTests
//
//  The share report is a privacy promise: what it contains is declared in
//  `PrivacyInfo.xcprivacy`, the privacy policy and App Store Connect. These
//  tests fail if the report, the policy or the manifest drift apart.
//

import XCTest
@testable import PawSanctuary

final class PlayStatsReportTests: XCTestCase {

    private func sampleReport(metrics: PlaytestMetrics = PlaytestMetrics()) -> PlayStatsReport {
        PlayStatsReport(appVersion: "1.0 (1)", playerLevel: 12, merges: 340,
                        rescues: 21, ambassadors: 2, mapAreasBuilt: 3,
                        tipsSeen: 9, timesOutOfKibble: 4, metrics: metrics)
    }

    /// The whole allowlist. Adding a line here means updating the privacy
    /// policy, the manifest and the App Store answers first.
    func testReportContainsExactlyTheDeclaredFields() {
        let labels = sampleReport().text
            .split(separator: "\n")
            .compactMap { line -> String? in
                guard let colon = line.firstIndex(of: ":") else { return nil }
                return String(line[..<colon])
            }
        XCTAssertEqual(labels, [
            "App version", "Player level", "Merges", "Rescues", "Ambassadors",
            "Map areas built", "Tutorial tips seen", "Times out of kibble",
            "Days with tracked activity",
            "Quests claimed (easy/medium/hard/legendary)",
            "Toolboxes placed", "Material units collected",
            "Daily tasks claimed", "Days all daily tasks done",
            "Board snapshots", "Average board space used",
            "Average spawners on board", "Average spawners stored",
        ])
    }

    func testReportCarriesNoCalendarDates() {
        var metrics = PlaytestMetrics()
        metrics.recordQuestClaim(.easy)
        metrics.recordBoardSample(spawnersOnBoard: 2, spawnersStashed: 1,
                                  occupiedCells: 20, unlockedCells: 40)
        let text = sampleReport(metrics: metrics).text
        XCTAssertNil(text.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression))
    }

    func testReportShowsCountsAndAverages() {
        var metrics = PlaytestMetrics()
        metrics.recordQuestClaim(.hard)
        metrics.recordBoardSample(spawnersOnBoard: 2, spawnersStashed: 1,
                                  occupiedCells: 20, unlockedCells: 40)
        let text = sampleReport(metrics: metrics).text
        XCTAssertTrue(text.contains("Player level: 12"))
        XCTAssertTrue(text.contains("Quests claimed (easy/medium/hard/legendary): 0/0/1/0"))
        XCTAssertTrue(text.contains("Average board space used: 50%"))
        XCTAssertTrue(text.contains("Average spawners on board: 2.0"))
        XCTAssertTrue(text.contains("Average spawners stored: 1.0"))
    }

    /// No samples is "unknown", not zero.
    func testReportSaysNotYetWhenThereIsNoBoardSample() {
        XCTAssertTrue(sampleReport().text.contains("Average board space used: not yet measured"))
    }

    /// Without version build settings the report cannot say which build it
    /// came from (and App Store Connect would not accept the upload).
    func testAppBundleHasAVersionNumber() {
        XCTAssertFalse(PlayStatsReport.bundleVersion.contains("unknown"), PlayStatsReport.bundleVersion)
    }

    @MainActor
    func testViewModelBuildsTheReportFromLiveState() {
        let vm = MergeBoardViewModel()
        vm.mergeCount = 77
        vm.commerce.wallEventsTotal = 5
        let report = vm.makePlayStatsReport(appVersion: "9.9 (9)")
        XCTAssertEqual(report.merges, 77)
        XCTAssertEqual(report.timesOutOfKibble, 5)
        XCTAssertEqual(report.appVersion, "9.9 (9)")
    }
}

final class PrivacyDisclosureTests: XCTestCase {

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// The policy hosted for App Store Connect must say what the app says.
    func testHostedPolicyMatchesTheInAppPolicy() throws {
        let hosted = try String(contentsOf: repoRoot.appendingPathComponent("docs/privacy/privacy-policy.md"),
                                encoding: .utf8)
        XCTAssertEqual(hosted, PrivacyPolicy.markdown(contactEmail: PrivacyContact.email))
    }

    func testPolicyCoversWhatGuideline511Requires() {
        for sending in [false, true] {
            let text = PrivacyPolicy.markdown(contactEmail: nil, sendingEnabled: sending)
            for heading in ["What stays on your device", "Who else can see it", "How long it is kept",
                            "Changing your mind and deleting your data", "Children", "Contact"] {
                XCTAssertTrue(text.contains("## \(heading)"), "\(heading), sending: \(sending)")
            }
        }
    }

    /// The policy describes reports only in a build that can send them.
    func testPolicyMentionsReportsOnlyWhileSendingIsOn() {
        let off = PrivacyPolicy.markdown(contactEmail: nil, sendingEnabled: false)
        for phrase in ["play stats", "report", "CloudKit"] {
            XCTAssertFalse(off.contains(phrase), phrase)
        }
        let on = PrivacyPolicy.markdown(contactEmail: nil, sendingEnabled: true)
        XCTAssertTrue(on.contains("## If you send your play stats"))
        XCTAssertTrue(on.contains("CloudKit"))
    }

    /// Trading stores Game Center IDs and names. Turning it on must put it back
    /// in the policy; while it is off the policy must not claim it happens.
    func testPolicyMentionsTradingOnlyWhileTradingIsOn() {
        for sending in [false, true] {
            let text = PrivacyPolicy.markdown(contactEmail: nil, sendingEnabled: sending)
            XCTAssertEqual(text.contains("Game Center"), cardTradingEnabled)
            XCTAssertEqual(text.localizedCaseInsensitiveContains("card trad"), cardTradingEnabled)
        }
    }

    func testProfileOffersSendingOnlyWhileItIsOn() {
        XCTAssertEqual(ProfilePrivacyLink.visible(sendingEnabled: false), [.privacyPolicy])
        XCTAssertEqual(ProfilePrivacyLink.visible(sendingEnabled: true), [.sendPlayStats, .privacyPolicy])
    }

    func testContactAddressAppearsOnlyWhenSet() {
        XCTAssertTrue(PrivacyPolicy.markdown(contactEmail: "a@example.com").contains("a@example.com"))
        XCTAssertFalse(PrivacyPolicy.markdown(contactEmail: nil).contains("@"))
    }

    /// The manifest is a static file, so this is what ties it to the switch.
    /// The entries to add are in `docs/privacy/cloudkit-setup.md`.
    func testManifestDeclaresReportsOnlyWhileSendingIsOnAndNeverTracking() throws {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent("PawSanctuary/PrivacyInfo.xcprivacy"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)

        let collected = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let types = Set(collected.compactMap { $0["NSPrivacyCollectedDataType"] as? String })
        let declared = PlayStatsDelivery.isEnabled ? ["ProductInteraction", "GameplayContent", "UserID"] : []
        XCTAssertEqual(types, Set(declared.map { "NSPrivacyCollectedDataType" + $0 }))
        for entry in collected {
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool, true)
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
            XCTAssertFalse((entry["NSPrivacyCollectedDataTypePurposes"] as? [String] ?? []).isEmpty)
        }
    }
}
