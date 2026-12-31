//
//  PlayStatsReport.swift
//  PawSanctuary
//
//  The text a player can choose to send the developer (Triage row 12,
//  option B). `PlayStatsDelivery` sends it.
//
//  **Every line here is a declared disclosure.** Before adding one, update
//  `PrivacyPolicy`, `PrivacyInfo.xcprivacy` (if it is a new Apple data type)
//  and `docs/privacy/app-store-privacy-answers.md`.
//  `PlayStatsReportTests` pins the list.
//
//  Never add: names, account / device / Game Center identifiers, calendar
//  dates, purchases or currency balances.
//

import Foundation

struct PlayStatsReport {
    let appVersion: String
    let playerLevel: Int
    let merges: Int
    let rescues: Int
    let ambassadors: Int
    let mapAreasBuilt: Int
    let tipsSeen: Int
    let timesOutOfKibble: Int
    let metrics: PlaytestMetrics

    /// What the player reads on screen is exactly what gets sent.
    var text: String {
        let m = metrics
        let lines = [
            "PawSanctuary play stats",
            "",
            "App version: \(appVersion)",
            "Player level: \(playerLevel)",
            "Merges: \(merges)",
            "Rescues: \(rescues)",
            "Ambassadors: \(ambassadors)",
            "Map areas built: \(mapAreasBuilt)",
            "Tutorial tips seen: \(tipsSeen)",
            "Times out of kibble: \(timesOutOfKibble)",
            "Days with tracked activity: \(m.activeDayCount)",
            "Quests claimed (easy/medium/hard/legendary): "
                + "\(m.questClaimsEasy)/\(m.questClaimsMedium)/\(m.questClaimsHard)/\(m.questClaimsLegendary)",
            "Toolboxes placed: \(m.toolboxesPlaced)",
            "Material units collected: \(m.materialUnitsAbsorbed)",
            "Daily tasks claimed: \(m.dailyTaskClaims)",
            "Days all daily tasks done: \(m.dailyTaskDaysFullySwept)",
            "Board snapshots: \(m.boardSampleCount)",
            "Average board space used: "
                + (m.measuredBoardOccupancy.map { "\(Int(($0 * 100).rounded()))%" } ?? Self.unmeasured),
            "Average spawners on board: " + Self.oneDecimal(m.measuredSpawnersOnBoard),
            "Average spawners stored: " + Self.oneDecimal(m.measuredSpawnersStashed),
        ]
        return lines.joined(separator: "\n")
    }

    private static let unmeasured = "not yet measured"

    private static func oneDecimal(_ value: Double?) -> String {
        value.map { String(format: "%.1f", $0) } ?? unmeasured
    }

    static var bundleVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info?["CFBundleVersion"] as? String ?? "unknown"
        return "\(version) (\(build))"
    }
}

extension MergeBoardViewModel {
    func makePlayStatsReport(appVersion: String = PlayStatsReport.bundleVersion) -> PlayStatsReport {
        PlayStatsReport(appVersion: appVersion,
                        playerLevel: playerLevel,
                        merges: mergeCount,
                        rescues: rescueCount,
                        ambassadors: ambassadors,
                        mapAreasBuilt: builtAreaCount,
                        tipsSeen: seenTutorialMoments.count,
                        timesOutOfKibble: commerce.wallEventsTotal,
                        metrics: playtestMetrics)
    }
}
