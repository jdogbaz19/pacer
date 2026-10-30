import SwiftUI

@main
struct PacerApp: App {
    @StateObject private var store = UsageStore()

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store)
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: store.ringImage)
                let parts = [store.showsSessionPercent ? store.sessionPercent : nil,
                             store.showsCountdown ? store.resetCountdown : nil].compactMap { $0 }
                if !parts.isEmpty {
                    Text(parts.joined(separator: " · "))
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
