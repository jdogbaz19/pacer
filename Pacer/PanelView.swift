import AppKit
import SwiftUI

extension Color {
    /// Supporting text. Darker (lighter in dark mode) than `.secondary`, which is hard to read on the panel.
    static let muted = Color.primary.opacity(0.78)
    /// Warning text that stays readable on both a light and a dark panel.
    static let warnText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.systemOrange : NSColor(red: 0.70, green: 0.33, blue: 0, alpha: 1)
    })

    /// Text for a percentage: plain until 60%, then orange, then red, in shades that stay readable on both panels.
    /// (The ring and meter fills use `levelColor`, which is darker than text needs to be on a dark panel.)
    static func levelText(_ percent: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            switch percent {
            case ..<60: return NSColor.labelColor
            case ..<85: return dark ? NSColor(srgbRed: 1.0, green: 0.62, blue: 0.24, alpha: 1) : NSColor(srgbRed: 0.70, green: 0.33, blue: 0, alpha: 1)
            default: return dark ? NSColor(srgbRed: 1.0, green: 0.42, blue: 0.38, alpha: 1) : NSColor(srgbRed: 0.75, green: 0.16, blue: 0.12, alpha: 1)
            }
        })
    }
}

/// The whole panel. One main screen, and two screens below it (Details and Settings), each with a back button.
struct PanelView: View {
    @ObservedObject var store: UsageStore
    @State private var screen = Screen.home

    enum Screen: Hashable {
        case home, details
        case settings(SettingsDestination?)
    }

    var body: some View {
        Group {
            if store.accounts.isEmpty {
                WelcomeView(store: store)
            } else {
                SmoothSwap(key: screen) {
                    switch screen {
                    case .home:
                        HomeView(store: store, openDetails: { screen = .details }, openSettings: { screen = .settings(nil) })
                    case .details:
                        DetailsView(store: store, back: { screen = .home })
                    case .settings(let destination):
                        SettingsView(store: store, destination: destination, go: { screen = .settings($0) }, home: { screen = .home })
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 320)
        // Start from the main screen again after the panel has been closed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            screen = .home
        }
        .onChange(of: store.accounts.isEmpty) { _, empty in if empty { screen = .home } }
    }
}

struct WelcomeView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(spacing: 14) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityLabel("Pacer logo")
            VStack(spacing: 4) {
                Text("Welcome to Pacer").font(.system(size: 17, weight: .medium))
                Text("Choose a service to sign in to. You can add more later.")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 8) {
                ForEach(Provider.allCases) { provider in
                    Button { store.addAccount(provider: provider, name: "") } label: {
                        Text("Sign in with \(provider.rawValue)").frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                }
            }
            Button("Quit Pacer") { NSApplication.shared.terminate(nil) }.buttonStyle(.link).font(.system(size: 12))
        }
        .padding(.vertical, 6)
    }
}


/// A checkbox whose label wraps onto extra lines instead of being cut off with "...".
struct WrappingToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? Color.accentColor : Color.muted)
                configuration.label.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}


/// A segmented control whose highlight slides to the chosen segment.
struct SlidingSegmented<T: Hashable>: View {
    var items: [T]
    @Binding var selection: T
    var label: (T) -> String
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                let on = item == selection
                Button { selection = item } label: {
                    Text(label(item))
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .foregroundStyle(on ? Color.primary : Color.muted)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(nsColor: .controlBackgroundColor))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.08)))
        .animation(.snappy(duration: 0.25), value: selection)
    }
}

private struct SwapHeights: PreferenceKey {
    static var defaultValue: [AnyHashable: CGFloat] = [:]
    static func reduce(value: inout [AnyHashable: CGFloat], nextValue: () -> [AnyHashable: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Swaps its content with a plain crossfade: the old and new page fade over each other for a moment, so something is
/// always on screen. The container never animates its height. The menu bar window follows every height change, so an
/// animated height makes the whole panel judder. Instead it holds the taller of the two pages while they cross, then
/// settles on the new page's height, so the window changes size at most once and the content never moves.
/// (`index` is unused now; it is kept so the callers don't change.)
struct SmoothSwap<Key: Hashable, Content: View>: View {
    var key: Key
    var index = 0
    @ViewBuilder var content: Content
    @State private var heights: [AnyHashable: CGFloat] = [:]
    @State private var held: CGFloat?
    @State private var settle: DispatchWorkItem?

    private static var fade: Animation { .easeInOut(duration: 0.16) }

    var body: some View {
        let current = heights[AnyHashable(key)]
        let height = current.map { max($0, held ?? 0) }
        ZStack(alignment: .top) {
            content
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { geo in
                    Color.clear.preference(key: SwapHeights.self, value: [AnyHashable(key): geo.size.height])
                })
                .id(key)
                .transition(.opacity)
        }
        .animation(Self.fade, value: key)
        .frame(height: height, alignment: .top)
        .mask { Rectangle().padding(.horizontal, -10) }   // clip the height only, so ring ticks and focus rings at the sides survive
        .onPreferenceChange(SwapHeights.self) { new in
            guard let next = new[AnyHashable(key)] else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { heights[AnyHashable(key)] = next }
        }
        .onChange(of: key) { old, _ in
            held = heights[AnyHashable(old)]
            settle?.cancel()
            let work = DispatchWorkItem {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { held = nil }
            }
            settle = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
        }
    }
}
