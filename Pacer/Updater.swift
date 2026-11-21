import SwiftUI
import Sparkle

/// Wraps Sparkle so the rest of Pacer can offer "Check for Updates…" and show whether a check is possible.
/// Sparkle checks the feed in `SUFeedURL` (Pacer-Info.plist) about once a day and shows its own update window.
final class Updater: ObservableObject {
    static let shared = Updater()

    private let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    @Published private(set) var canCheck = false

    private init() {
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    func checkForUpdates() {
        // Pacer is a menu bar app, so bring it forward or Sparkle's window opens behind other apps.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { objectWillChange.send(); controller.updater.automaticallyChecksForUpdates = newValue }
    }
}
