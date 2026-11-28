//
//  PrivacyPolicy.swift
//  PawSanctuary
//
//  The privacy policy shown in the app (App Review Guideline 5.1.1(i)).
//  `docs/privacy/privacy-policy.md` is the copy to host for App Store Connect;
//  `PrivacyDisclosureTests` fails if the two differ.
//
//  Revisit before shipping any of: an ad SDK (AdMob), downloaded event data,
//  iCloud / CloudKit being switched on, or any new data leaving the device.
//

import Foundation

enum PrivacyContact {
    /// The owner's chosen public contact address. Until it is set, the policy
    /// points players to the support link on the App Store page.
    static let email: String? = nil
}

enum PrivacyPolicy {

    struct Section: Identifiable {
        let title: String
        let body: String
        var id: String { title }
    }

    static let effectiveDate = "25 November 2026"

    static func sections(contactEmail: String?) -> [Section] {
        let contact = contactEmail.map { "Email \($0)." }
            ?? "Use the support link on PawSanctuary's App Store page. If you are testing through TestFlight, use TestFlight's Send Beta Feedback."
        return [
            Section(title: "The short version",
                    body: "PawSanctuary does not track you and does not send your play stats to us on its own. We receive them only if you choose to send them."),
            Section(title: "What stays on your device",
                    body: "Your game progress, settings and simple play counts (such as quests claimed and how full your board is) are saved on your device. If iCloud saving is available, Apple can sync your game save through your own iCloud account. We cannot read it."),
            Section(title: "If you send your play stats",
                    body: "In your profile you can read a play stats report and then send it to us with the Send button, when sending is available. The report holds the app version, game progress (such as level, merges and areas built) and play counts. It has no name, email address, device identifier, purchase history or calendar dates of your play. The screen shows the full report before you send it.\n\nIt is sent through Apple's CloudKit service and stored for this app, where we can read it. Apple also records when it was sent and an ID it creates for your iCloud account in this app. That ID does not show us your name or email address, but it can link reports sent from the same account. You need to be signed in to iCloud to send. We use reports only to understand how the game is played and to improve it. We do not use them for advertising or tracking."),
            Section(title: "Game Center, purchases and other Apple services",
                    body: "Opening the card album can sign you in to Game Center. If card trading is available and you send a card, a trade record holding both players' Game Center IDs and display names, the card and the time sent is stored in Apple's CloudKit service for this app so the other player can receive it. We can access that record, and use it only to deliver the trade. Apple handles in-app purchases; we do not receive your payment details. Apple's own privacy policy covers its services, including any diagnostics you agree to share with developers."),
            Section(title: "Who else can see it",
                    body: "We do not sell your information or share it with advertisers or data brokers. This version contains no third-party analytics or advertising software. Apple stores sent reports for us in CloudKit. If you write to us, your message also passes through email or support services. Any provider we use must protect your information at least as well as this policy requires."),
            Section(title: "How long it is kept",
                    body: "We delete play stats reports, including any copies we make, and privacy messages within 12 months of receiving them. Game saves stay on your device until you delete the app; any iCloud copy is managed through your iCloud account."),
            Section(title: "Changing your mind and deleting your data",
                    body: "Sending is always optional, and nothing in the game depends on it. To stop, simply do not send again. To delete reports, open Send my play stats on the device that sent them and tap Delete the reports I've sent. If you no longer have that device or have removed the app, or want trade records deleted, contact us and include any reference numbers you kept."),
            Section(title: "Children",
                    body: "PawSanctuary is not directed to children under 13, and players under 13 should not send us reports or messages. If you believe a child has sent us information, contact us and we will delete it."),
            Section(title: "Contact", body: contact),
        ]
    }

    static func markdown(contactEmail: String?) -> String {
        let body = sections(contactEmail: contactEmail)
            .map { "## \($0.title)\n\n\($0.body)\n" }
            .joined(separator: "\n")
        return "# PawSanctuary Privacy Policy\n\nEffective \(effectiveDate)\n\n" + body
    }
}
