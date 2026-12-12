//
//  RemoteEventExport.swift
//  PawSanctuary
//
//  Remote event data, task 7.2.7 (specs/Spec_RemoteEventData.md §8, §10):
//  the compiled calendar written out as a schema-1 event file. It is the
//  starting point for the first published file, which changes nothing for
//  players. Run through `scripts/eventcatalog.swift export`.
//
//  Debug builds only: a shipped app never writes event files.
//

#if DEBUG

import Foundation
import SwiftUI
import UIKit

enum RemoteEventExport {

    /// Every compiled event the file format can express. The legacy coin
    /// event has no file form and stays compiled (§5.3: compiled events
    /// absent from a file stay).
    static func compiledCalendarFile(revision: Int) -> RemoteEventFile {
        let catalog = EventCatalog.compiled
        let kinds = Dictionary(catalog.windows.map { ($0.id, $0.kind) }, uniquingKeysWith: { first, _ in first })
        var entries: [RemoteEventEntry] = []
        for event in catalog.events {
            guard let kind = kinds[event.id] ?? nil else { continue }
            entries.append(RemoteEventEntry(
                id: event.id, kind: kind.rawValue, name: event.name, tagline: event.tagline, icon: event.icon,
                accentColor: hex(event.accentColor), gradientColors: event.gradientColors.map(hex),
                start: iso(event.startDate), end: iso(event.endDate),
                priority: event.priority, minLevel: event.minLevel,
                track: catalog.tracks[event.id].map(remoteTrack)))
        }
        for board in catalog.parallelBoardEvents {
            entries.append(RemoteEventEntry(
                id: board.id, kind: RemoteEventKind.parallelBoard.rawValue, name: board.name, icon: board.icon,
                start: iso(board.startDate), end: iso(board.endDate), chainID: board.chainID,
                track: catalog.tracks[board.id].map(remoteTrack)))
        }
        for drive in catalog.kibbleDriveEvents {
            entries.append(RemoteEventEntry(
                id: drive.id, kind: RemoteEventKind.kibbleDrive.rawValue, name: drive.name, icon: drive.icon,
                start: iso(drive.startDate), end: iso(drive.endDate)))
        }
        return RemoteEventFile(schemaVersion: RemoteEventFileValidator.supportedSchemaVersion,
                               revision: revision, generatedAt: nil, minAppBuild: 0, events: entries)
    }

    /// The bytes to publish. Compact with sorted keys: stable between runs,
    /// so a diff shows only real changes, and well under the size limit.
    static func data(for file: RemoteEventFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    static func hex(_ color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        let rgb = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
        // `#RRGGBB` reads back as opaque, so alpha is written only when it matters.
        return byte(a) == 255 ? rgb : rgb + String(format: "%02X", byte(a))
    }

    private static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private static func remoteTrack(_ track: [TrackMilestone]) -> [RemoteMilestone] {
        func rewards(_ list: [OrderReward]) -> [RemoteReward] {
            list.map { RemoteReward(kind: $0.kind.rawValue, amount: $0.amount,
                                    payloadID: $0.payloadID, payloadTier: $0.payloadTier) }
        }
        return track.map { RemoteMilestone(index: $0.index, threshold: $0.threshold,
                                           free: rewards($0.freeRewards), paid: rewards($0.paidRewards)) }
    }
}

#endif
