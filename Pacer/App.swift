import SwiftUI

@main
struct PacerApp: App {
    @StateObject private var store = UsageStore()

    init() {
        CrashReporter.shared.start()
        // Start Sparkle now, not when Settings is first opened, so its daily automatic check runs for everyone.
        _ = Updater.shared
        Relauncher.start()
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store)
        } label: {
            MenuBarStyleLabel(store: store, style: store.menuBarStyle)
                .onAppear { FirstLaunch.openMenuIfNew(accountsEmpty: store.accounts.isEmpty) }
        }
        .menuBarExtraStyle(.window)
    }
}
