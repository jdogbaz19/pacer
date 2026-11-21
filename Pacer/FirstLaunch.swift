import AppKit

/// Opens the menu by itself the first time Pacer runs on a Mac, so a new install shows the sign-in screen straight
/// away instead of leaving the user hunting for a small icon in the menu bar.
enum FirstLaunch {
    private static let key = "pacer.didFirstOpen"

    /// Call when the menu bar item appears. Only a fresh install (no accounts yet) opens the menu. An existing
    /// install that is being updated is marked as done without opening anything. Runs at most once ever.
    @MainActor static func openMenuIfNew(accountsEmpty: Bool) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        guard accountsEmpty else { return }
        click(attempt: 0)
    }

    /// SwiftUI has no call to open a MenuBarExtra, so find its status item button and click it. The status item
    /// can take a moment to exist, so look a few times.
    @MainActor private static func click(attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0.6 : 0.4)) {
            if let button = statusButton() {
                button.performClick(nil)
            } else if attempt < 8 {
                click(attempt: attempt + 1)
            }
        }
    }

    @MainActor private static func statusButton() -> NSStatusBarButton? {
        for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBar") {
            if let button = find(in: window.contentView) { return button }
        }
        return nil
    }

    private static func find(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for sub in view.subviews { if let button = find(in: sub) { return button } }
        return nil
    }
}
