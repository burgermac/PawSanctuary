//
//  EventCatalog.swift
//  PawSanctuary
//
//  Remote event data, task 7.2.1 (specs/Spec_RemoteEventData.md §3, §10):
//  the seam every event registry reads through, so a later step can merge a
//  downloaded event file over the calendar compiled into the build.
//
//  `effective` is the catalog installed at launch by `EventCatalogLoader`
//  (task 7.2.5), or `compiled` when nothing was installed. It is the one
//  place where the effective lists come from:
//
//      EventRegistry.allEvents              → effective.events
//      ProgressTrackRegistry.tracks         → effective.tracks
//      ParallelBoardEventRegistry.allEvents → effective.parallelBoardEvents
//      KibbleDriveRegistry.allEvents        → effective.kibbleDriveEvents
//
//  The literals themselves stay in their registries, renamed `compiled…`,
//  as the fallback (§5.2). Out of scope here and staying code: the Kibble
//  Drive ladder (`KibbleDriveLadder.rungs`), rider numbers, and
//  `RewardTableRegistry` (§4.2, Q5).
//

import Foundation
import os

/// One complete set of event content: the four schedules and the track
/// tables they key into. A value type so a merged catalog (task 7.2.4) can
/// be built off to the side and installed whole.
struct EventCatalog: Sendable {
    let events: [EventDefinition]
    let tracks: [String: [TrackMilestone]]
    let parallelBoardEvents: [ParallelBoardEventDefinition]
    let kibbleDriveEvents: [KibbleDriveEventDefinition]

    /// The calendar compiled into this build. Always valid, always
    /// available: the fallback for offline, first launch, no cache, or a
    /// rejected file (§5.2).
    static let compiled = EventCatalog(
        events: EventRegistry.compiledEvents,
        tracks: ProgressTrackRegistry.compiledTracks,
        parallelBoardEvents: ParallelBoardEventRegistry.compiledEvents,
        kibbleDriveEvents: KibbleDriveRegistry.compiledEvents
    )

    /// The catalog every registry reads: the one installed at launch, else
    /// `compiled`.
    static var effective: EventCatalog { launchSlot.value ?? compiled }

    /// Installs the launch catalog. Only the first call counts: it has to
    /// happen before `MergeBoardViewModel` is built (`ProgressTrack` captures
    /// its registry at init, §5.4), and a running session never sees its
    /// events change. Returns whether this call installed it.
    @discardableResult
    static func install(_ catalog: EventCatalog) -> Bool {
        launchSlot.install(catalog)
    }

    static var isInstalled: Bool { launchSlot.value != nil }

    private static let launchSlot = EventCatalogSlot()
}

/// A catalog that can be set once and read from any thread.
final class EventCatalogSlot: Sendable {
    private let stored = OSAllocatedUnfairLock<EventCatalog?>(initialState: nil)

    var value: EventCatalog? { stored.withLock { $0 } }

    @discardableResult
    func install(_ catalog: EventCatalog) -> Bool {
        stored.withLock { current in
            guard current == nil else { return false }
            current = catalog
            return true
        }
    }
}
