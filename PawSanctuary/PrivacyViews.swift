//
//  PrivacyViews.swift
//  PawSanctuary
//
//  The send-my-play-stats screen and the in-app privacy policy, both pushed
//  from `ProfileView`. Nothing is sent unless the player taps Send
//  (`PlayStatsSender`). `ProfileView` leaves the send screen out entirely while
//  sending is switched off.
//

import SwiftUI

/// The privacy rows on the profile screen.
enum ProfilePrivacyLink: CaseIterable {
    case sendPlayStats, privacyPolicy

    static func visible(sendingEnabled: Bool) -> [ProfilePrivacyLink] {
        sendingEnabled ? allCases : [.privacyPolicy]
    }
}

struct SendPlayStatsView: View {
    let report: String
    var sender = PlayStatsSender.shared
    @State private var confirmingDelete = false

    private var hasSent: Bool {
        if case .sent = sender.status { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Sending is optional and helps improve the game. Nothing is sent unless you tap Send. The report goes to PawSanctuary's developer through Apple's iCloud service (CloudKit).")
                    .font(.system(size: 14))
                Text("It includes the report below, the time sent, and an ID Apple creates for your iCloud account in this app. It doesn't include your name or email address. Players under 13: please don't send a report.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)

                Text("The report:")
                    .font(.system(size: 13, weight: .semibold))
                Text(report)
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.secondarySystemBackground)))

                Button {
                    Task { await sender.send(report) }
                } label: {
                    Label("Send to developer", systemImage: "paperplane.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!sender.isEnabled || sender.status == .working || hasSent)

                statusLine

                if sender.isEnabled && !sender.sentIDs.isEmpty {
                    Button("Delete the reports I've sent", role: .destructive) {
                        confirmingDelete = true
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .disabled(sender.status == .working)
                    Text("Reference numbers:\n" + sender.sentIDs.joined(separator: "\n"))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                }

                NavigationLink("Privacy policy") { PrivacyPolicyView() }
                    .font(.system(size: 13, weight: .semibold))
            }
            .padding()
        }
        .navigationTitle("Send play stats")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { sender.beginVisit() }
        .confirmationDialog("Delete the reports you've sent from this device?",
                            isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Task { await sender.deleteSentReports() }
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch sender.status {
        case .idle: EmptyView()
        case .working: ProgressView()
        case .sent(let reference): note("Sent. Thank you! Reference: \(reference)")
        case .deleted: note("Your sent reports were deleted.")
        case .failed(let message): note(message)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .semibold))
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Effective \(PrivacyPolicy.effectiveDate)")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                ForEach(PrivacyPolicy.sections(contactEmail: PrivacyContact.email)) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title)
                            .font(.system(size: 15, weight: .bold))
                        Text(section.body)
                            .font(.system(size: 14))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
