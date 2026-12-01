//
//  EventCatalogLoader.swift
//  PawSanctuary
//
//  Remote event data, task 7.2.5 (specs/Spec_RemoteEventData.md §5.2, §5.4):
//  reads the cached event file once at launch and installs the merged
//  catalog before `MergeBoardViewModel` is built.
//
//  No network. Nothing writes the cache yet, so on a real install there is no
//  file and the installed catalog is the compiled calendar plus the save's
//  pins. The downloader (task 7.2.6) writes the cache, and owns the signature
//  check in V1: this loader does not verify one, so 7.2.6 must not leave an
//  unverified file at the cache path.
//

import Foundation

/// What the loader did with the cached file.
enum EventCatalogLoadOutcome: Equatable {
    /// No cache file.
    case noFile
    case usedFile(revision: Int)
    /// The file broke a rule, either on its own or after pins were applied.
    case rejected(RemoteEventFileRejection)
    /// `revision` is not above `compiledCatalogRevision` (§5.2).
    case notNewer(revision: Int)
    /// This build is below the file's `minAppBuild` (§4.1).
    case needsNewerBuild(minAppBuild: Int)
}

struct EventCatalogLoad {
    let catalog: EventCatalog
    let outcome: EventCatalogLoadOutcome
}

enum EventCatalogLoader {

    /// The catalog to run with, given the cached file's bytes (`nil` when
    /// there is none) and the save's pins. Pins apply whatever happens to the
    /// file. Pure, apart from asking the system whether icon names resolve.
    static func load(cacheData: Data?, pins: [String: EventPin], now: Date,
                     appBuild: Int, compiledRevision: Int = compiledCatalogRevision,
                     base: EventCatalog = .compiled) -> EventCatalogLoad {
        func withoutFile(_ outcome: EventCatalogLoadOutcome) -> EventCatalogLoad {
            let merge = EventCatalog.merging(base: base, content: nil, pins: pins, now: now)
            return EventCatalogLoad(catalog: merge.catalog, outcome: outcome)
        }

        guard let cacheData else { return withoutFile(.noFile) }

        let file: ValidatedRemoteEventFile
        switch RemoteEventFileValidator.validate(cacheData, baseline: base.windows) {
        case .success(let valid):     file = valid
        case .failure(let rejection): return withoutFile(.rejected(rejection))
        }
        guard file.revision > compiledRevision else {
            return withoutFile(.notNewer(revision: file.revision))
        }
        guard appBuild >= file.minAppBuild else {
            return withoutFile(.needsNewerBuild(minAppBuild: file.minAppBuild))
        }

        let merge = EventCatalog.merging(base: base, content: file.content(), pins: pins, now: now)
        if let rejection = merge.fileRejection {
            return EventCatalogLoad(catalog: merge.catalog, outcome: .rejected(rejection))
        }
        return EventCatalogLoad(catalog: merge.catalog, outcome: .usedFile(revision: file.revision))
    }

    /// The cache file's bytes, or `nil` when it is missing or unreadable.
    /// Reads at most one byte past the size limit, which is enough for V1 to
    /// reject an oversize file without loading all of it.
    static func readCache(at url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do { return try handle.read(upToCount: remoteEventFileMaxBytes + 1) ?? Data() }
        catch { return nil }
    }

    /// `CFBundleVersion` as a whole number. Anything else counts as 0, so a
    /// file that asks for a minimum build is ignored.
    static func buildNumber(from bundleVersion: String?) -> Int {
        bundleVersion.flatMap(Int.init) ?? 0
    }

    /// Called once, from `MergeGameApp.init()`, before any view or view model
    /// exists. Does nothing under tests: the test host is the app, and every
    /// suite expects the compiled calendar.
    static func installAtLaunch(now: Date = Date()) {
        guard !GameStore.isRunningUnderTests else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let outcome = loadAndInstall(cacheURL: GameStore.eventCatalogCacheURL,
                                     bundleVersion: version, now: now) {
            EventCatalog.install($0)
        }
        if outcome != .noFile {
            print("[EventCatalogLoader] cached event file: \(outcome)")
        }
    }

    /// The launch wiring: reads the cache and the save's pins, builds the
    /// catalog and hands it to `install`. Separate from `installAtLaunch` so
    /// tests can run it without touching the process-wide catalog.
    static func loadAndInstall(cacheURL: URL, bundleVersion: String?, now: Date,
                               install: (EventCatalog) -> Void) -> EventCatalogLoadOutcome {
        let result = load(cacheData: readCache(at: cacheURL),
                          pins: GameStore.peekEventPins(), now: now,
                          appBuild: buildNumber(from: bundleVersion))
        install(result.catalog)
        return result.outcome
    }
}
