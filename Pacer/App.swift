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
                if store.showsCountdown, let left = store.resetCountdown {
                    Text(left)
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
