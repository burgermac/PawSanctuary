# Card Trading Off Implementation Plan

> **For agentic workers:** execute with superpowers:test-driven-development, inline in one session. Steps use checkbox syntax.

**Goal:** Ship with card trading switched off by one compile-time setting.

**Architecture:** A global constant seeds an overridable view-model property so tests can run both states. Gates sit in the view model, in the CloudKit backend and in `CardAlbumView`.

**Tech Stack:** SwiftUI, XCTest.

**Spec:** `docs/superpowers/specs/2026-11-28-card-trading-off-design.md`

## Global Constraints
- Tuning constants go at the bottom of `AnimalSpecies.swift`. No force-unwraps in new code. No persisted-shape change.
- Off copy, verbatim: "Cards you own more than once. Convert them to Stars." and "Open more packs to collect duplicates and turn them into Stars."

## Review Focus
- A save already holding incoming or outgoing trades: kept byte for byte, never claimed or granted while off (Task 1 tests).
- A duplicate card tapped while off: it stays in inventory and the daily send count does not move (Task 1).
- Game Center already authenticated in memory while off: the switch still blocks send, claim and friend loading (Task 1).
- Signed in to iCloud while off: CloudKit is still not used (Task 1, truth table).
- Duplicates still convert to Stars while off (Task 1).

### Task 1: The switch and its gates
**Files:** Create `PawSanctuaryTests/CardTradingSwitchTests.swift`; modify `AnimalSpecies.swift`, `MergeBoardViewModel.swift`, `CardTrading.swift`, `CardAlbumView.swift`.

**Produces:**
- `let cardTradingEnabled: Bool`
- `MergeBoardViewModel.isCardTradingEnabled: Bool` (defaults to the constant)
- `MergeBoardViewModel.gameCenterAuthenticator: (@escaping (String, String) -> Void) -> Void`
- `CardTradeBackend.canUseCloud(tradingEnabled: Bool, hasICloudAccount: Bool) -> Bool`
- `CardAlbumView.AlbumTab.visible(tradingEnabled: Bool) -> [AlbumTab]`
- `CardAlbumView.duplicatesSubtitle(tradingEnabled:)`, `CardAlbumView.emptyDuplicatesMessage(tradingEnabled:)` -> `String`

- [ ] Add the seams with today's behaviour (no gates), then write the tests and run them: the off-state tests fail.
- [ ] Add the gates: `ensureGameCenterAuthenticated`, `sendDuplicateCard`, `claimIncomingTrade`, `refreshIncomingTrades`, `refreshOutgoingTrades`, `loadGCFriends`, `canUseCloud`, visible tabs, Send button, copy. Tests pass.
- [ ] Full suite, then mutation check: remove the gates one at a time and see a test fail.
- [ ] Commit.

### Task 2: Look at it and open the PR
- [ ] Card album on the Simulator: two tabs, no Send button, new copy. Back up and restore the save.
- [ ] Open the PR; record that it overlaps #182 in two files.
