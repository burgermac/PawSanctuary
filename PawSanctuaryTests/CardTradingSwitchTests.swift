//
//  CardTradingSwitchTests.swift
//  PawSanctuaryTests
//
//  Q23 (b), 28 Nov 2026: card trading ships switched off
//  (docs/superpowers/specs/2026-11-28-card-trading-off-design.md). With the switch off
//  there is no trading UI, no Game Center sign-in, no CloudKit call, and no trade can
//  be sent, fetched or claimed. Stored trade data is left alone. No save change.
//

import XCTest
@testable import PawSanctuary

@MainActor
final class CardTradingSwitchTests: XCTestCase {

    private let friend = GameCenterFriend(id: "friend-1", alias: "pal", displayName: "Pal")

    /// Signed in to Game Center in memory, so the switch is the only thing that can block.
    private func makeViewModel(tradingEnabled: Bool) -> MergeBoardViewModel {
        let vm = MergeBoardViewModel()
        vm.isCardTradingEnabled = tradingEnabled
        vm.gameCenterAuthenticator = { _ in }
        vm.cardInventory = [:]
        vm.completedAlbumIDs = []
        vm.claimedCollectionPrizeIDs = []
        vm.claimedTradeIDs = []
        vm.pendingIncomingTrades = []
        vm.pendingOutgoingTrades = []
        vm.cardsSentToday = 0
        vm.lastCardSendDate = nil
        vm.starCount = 0
        vm.gcIsAuthenticated = true
        vm.gcLocalPlayerID = "me"
        vm.gcLocalPlayerAlias = "Me"
        vm.gcFriends = [friend]
        return vm
    }

    private func firstCardID() throws -> String {
        try XCTUnwrap(CardRegistry.allCards.first?.id)
    }

    private func incomingTrade() throws -> CardTrade {
        CardTrade(cardID: try firstCardID(),
                  fromPlayerID: friend.id, fromDisplayName: friend.displayName,
                  toPlayerID: "me", toDisplayName: "Me",
                  sentAt: Date(timeIntervalSince1970: 0), status: .pending)
    }

    // MARK: The shipped setting

    func testCardTradingShipsSwitchedOff() {
        XCTAssertFalse(cardTradingEnabled)
        XCTAssertFalse(MergeBoardViewModel().isCardTradingEnabled)
    }

    // MARK: CloudKit

    func testCloudKitIsUsedOnlyWithTradingOnAndAnICloudAccount() {
        XCTAssertFalse(CardTradeBackend.canUseCloud(tradingEnabled: false, hasICloudAccount: true))
        XCTAssertFalse(CardTradeBackend.canUseCloud(tradingEnabled: false, hasICloudAccount: false))
        XCTAssertFalse(CardTradeBackend.canUseCloud(tradingEnabled: true, hasICloudAccount: false))
        XCTAssertTrue(CardTradeBackend.canUseCloud(tradingEnabled: true, hasICloudAccount: true))
    }

    // MARK: Game Center sign-in

    func testOffNeverAsksGameCenterToSignIn() {
        let vm = makeViewModel(tradingEnabled: false)
        var asked = 0
        vm.gameCenterAuthenticator = { _ in asked += 1 }
        vm.ensureGameCenterAuthenticated()
        XCTAssertEqual(asked, 0)
    }

    func testOnAsksGameCenterToSignInOnce() {
        let vm = makeViewModel(tradingEnabled: true)
        var asked = 0
        vm.gameCenterAuthenticator = { _ in asked += 1 }
        vm.ensureGameCenterAuthenticated()
        vm.ensureGameCenterAuthenticated()
        XCTAssertEqual(asked, 1)
    }

    // MARK: Send, claim, friends

    func testOffSendingKeepsTheCardAndRecordsNothing() throws {
        let vm = makeViewModel(tradingEnabled: false)
        let cardID = try firstCardID()
        vm.cardInventory = [cardID: 2]
        vm.sendDuplicateCard(cardID, to: friend)
        XCTAssertEqual(vm.cardInventory[cardID], 2)
        XCTAssertTrue(vm.pendingOutgoingTrades.isEmpty)
        XCTAssertEqual(vm.cardsSentToday, 0)
        XCTAssertNil(vm.lastCardSendDate)
    }

    func testOffAStoredIncomingTradeIsKeptAndNotGranted() throws {
        let vm = makeViewModel(tradingEnabled: false)
        let trade = try incomingTrade()
        vm.pendingIncomingTrades = [trade]
        vm.claimIncomingTrade(trade)
        XCTAssertEqual(vm.pendingIncomingTrades, [trade])
        XCTAssertEqual(vm.cardInventory[trade.cardID, default: 0], 0)
        XCTAssertTrue(vm.claimedTradeIDs.isEmpty)
    }

    func testOnAStoredIncomingTradeFromAFriendIsStillClaimable() throws {
        let vm = makeViewModel(tradingEnabled: true)
        let trade = try incomingTrade()
        vm.pendingIncomingTrades = [trade]
        vm.claimIncomingTrade(trade)
        XCTAssertTrue(vm.pendingIncomingTrades.isEmpty)
        XCTAssertEqual(vm.cardInventory[trade.cardID], 1)
        XCTAssertEqual(vm.claimedTradeIDs, [trade.id])
    }

    // Loading friends asks GameKit, which reports none in tests, so a load that
    // ran at all would empty the list that was there.
    func testOffLoadingFriendsDoesNothing() async {
        let vm = makeViewModel(tradingEnabled: false)
        await vm.loadGCFriends()
        XCTAssertEqual(vm.gcFriends, [friend])
    }

    func testOffRefreshingTradesTouchesNothing() async throws {
        let vm = makeViewModel(tradingEnabled: false)
        let trade = try incomingTrade()
        vm.pendingIncomingTrades = [trade]
        vm.pendingOutgoingTrades = [trade]
        await vm.refreshIncomingTrades()
        await vm.refreshOutgoingTrades()
        XCTAssertEqual(vm.gcFriends, [friend])
        XCTAssertEqual(vm.pendingIncomingTrades, [trade])
        XCTAssertEqual(vm.pendingOutgoingTrades, [trade])
    }

    // MARK: What keeps working

    func testOffDuplicatesStillConvertToStars() throws {
        let vm = makeViewModel(tradingEnabled: false)
        let card = try XCTUnwrap(CardRegistry.allCards.first)
        vm.cardInventory = [card.id: 3]
        XCTAssertEqual(vm.convertAllDuplicatesToStars(), 2 * card.rarity.duplicateStars)
        XCTAssertEqual(vm.cardInventory[card.id], 1)
    }

    // MARK: Screens

    func testOffTheAlbumHasNoInboxTab() {
        XCTAssertEqual(CardAlbumView.AlbumTab.visible(tradingEnabled: false), [.albums, .dupes])
        XCTAssertEqual(CardAlbumView.AlbumTab.visible(tradingEnabled: true), [.albums, .dupes, .inbox])
    }

    func testOffTheDuplicatesCopyDoesNotMentionFriendsOrTrading() {
        XCTAssertEqual(CardAlbumView.duplicatesSubtitle(tradingEnabled: false),
                       "Cards you own more than once. Convert them to Stars.")
        XCTAssertEqual(CardAlbumView.emptyDuplicatesMessage(tradingEnabled: false),
                       "Open more packs to collect duplicates and turn them into Stars.")
        XCTAssertEqual(CardAlbumView.duplicatesSubtitle(tradingEnabled: true),
                       "Cards you own more than once. Send to friends or convert to Stars.")
        XCTAssertEqual(CardAlbumView.emptyDuplicatesMessage(tradingEnabled: true),
                       "Open more packs to collect duplicates and earn Stars or trade with friends.")
    }
}
