import SwiftUI

/// Settings → About: what Pacer keeps and sends, how to reach the developer, and a way to erase everything Pacer saved.
struct AboutSection: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var crashes = CrashReporter.shared
    @State private var confirmsDelete = false

    static let supportEmail = "brawleydevelopments@gmail.com"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            block("Privacy") {
                note("Pacer has no server and no analytics. It sends nothing to its developer unless you choose to email a problem report.")
                note("You sign in on the service's own page (claude.ai, chatgpt.com or gemini.google.com). Pacer never sees or stores your password. It asks that service only for your usage numbers, and keeps your sign-in in macOS web storage on this Mac. A Gemini account read from the Gemini Mac app uses that app's local data instead.")
                note("Once a day Pacer asks github.com for a small file that lists the latest version, so it can offer updates. That check sends no accounts or usage. You can turn it off in Settings.")
            }
            block("Saved on this Mac") {
                note("Your accounts and nicknames, 30 days of usage history, each week's peak usage for Streaks (kept until you delete it), a small file the widget reads, and up to 10 problem reports.")
            }
            block("Problem reports") {
                note("If Pacer crashes or stops unexpectedly, it saves a report and asks next time whether to email it to the developer. A report has the app and macOS versions, the crash details and Pacer's last steps, not your accounts, usage or sign-in details. You see the email before it's sent.")
                if !crashes.keptReports.isEmpty {
                    Button(crashes.keptReports.count == 1 ? "Email the saved report…" : "Email the latest reports (\(min(crashes.keptReports.count, 5)))…") {
                        crashes.sendKeptReports()
                    }
                    .buttonStyle(.link).font(.system(size: 12))
                }
            }
            block("Contact") {
                Link(Self.supportEmail, destination: URL(string: "mailto:\(Self.supportEmail)")!)
                    .font(.system(size: 12))
            }
            block("Delete my data") {
                if confirmsDelete {
                    note("This signs out and removes every account, and erases history, streaks, widget data and problem reports. Your display settings stay. It can't be undone.")
                    HStack {
                        Button("Delete everything", role: .destructive) {
                            store.deleteAllData()
                            confirmsDelete = false
                        }
                        Button("Cancel") { confirmsDelete = false }
                    }
                } else {
                    Button("Delete my data…") { confirmsDelete = true }
                        .buttonStyle(.link).foregroundStyle(.red)
                }
            }
        }
    }

    private func block<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.muted)
            content()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
    }
}
