import AppKit
import SwiftUI

/// The pages below the Settings list.
enum SettingsDestination: Hashable {
    case menuBar, rings, alerts, colors, about
    case account(UUID)
}

/// Settings as a short grouped list. Each row with an arrow opens its own page, so nothing is a long form.
struct SettingsView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var updater = Updater.shared
    var destination: SettingsDestination?
    var go: (SettingsDestination?) -> Void
    var home: () -> Void

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(version) (\($0))" } ?? version
    }

    var body: some View {
        Group {
            switch destination {
            case nil: list
            case .menuBar: page("Menu bar") { MenuBarStylePage(store: store) }
            case .rings: page("Menu bar rings") { MenuBarRingsPage(store: store) }
            case .alerts: page("Alerts") { AlertsPage(store: store) }
            case .colors: page("Ring colors") { ColorsPage(store: store) }
            case .about: page("About") { AboutSection(store: store) }
            case .account(let id): page("Account") { AccountPage(store: store, accountID: id, done: { go(nil) }) }
            }
        }
        .font(.system(size: 13))
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            PanelHeader(back: "Overview", title: "Settings", onBack: home)
                .padding(.bottom, 6)
            section("Menu bar") {
                row("Style and text", value: store.menuBarStyle.label) { go(.menuBar) }
                Divider()
                row("Rings in the menu bar", value: "\(store.shownRingSlots.count) of \(store.ringSlots.count)") { go(.rings) }
            }
            section("Alerts and colors") {
                row("Alerts") { go(.alerts) }
                Divider()
                row("Ring colors") { go(.colors) }
            }
            section("Accounts") {
                ForEach(Array(store.accounts.enumerated()), id: \.element.id) { index, account in
                    if index > 0 { Divider() }
                    accountRow(account)
                }
                Divider()
                addAccountRow
            }
            section("General") {
                toggleRow("Launch at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
                Divider()
                toggleRow("Pulse near the limit", isOn: $store.pulseNearLimit)
                Divider()
                toggleRow("Check for updates automatically", isOn: Binding(get: { updater.automaticallyChecks }, set: { updater.automaticallyChecks = $0 }))
                Divider()
                row("Check for update", value: Self.versionText) { updater.checkForUpdates() }
                Divider()
                row("About and privacy") { go(.about) }
            }
            HStack {
                Text("Pacer \(Self.versionText)").font(.system(size: 11)).foregroundStyle(Color.muted)
                Spacer(minLength: 8)
                Button("Quit Pacer") { NSApplication.shared.terminate(nil) }.fixedSize()
            }
            .padding(.top, 10)
        }
    }

    private func page<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PanelHeader(back: "Settings", title: title, onBack: { go(nil) })
            content()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold)).tracking(0.5).foregroundStyle(Color.muted)
                .padding(.top, 8)
            VStack(spacing: 0, content: content)
        }
    }

    private func row(_ title: String, value: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                Spacer(minLength: 8)
                if let value { Text(value).foregroundStyle(Color.muted).lineLimit(1) }
                chevron
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.muted)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func accountRow(_ account: Account) -> some View {
        let state = store.state(account.id)
        let peak = [state.usage?.short, state.usage?.long].compactMap { $0?.percent }.max()
        return Button { go(.account(account.id)) } label: {
            HStack(spacing: 8) {
                Circle().fill(state.signedOut || peak == nil ? Color.primary.opacity(0.25) : levelColor(peak ?? 0))
                    .frame(width: 9, height: 9)
                Text(account.label).lineLimit(1)
                Spacer(minLength: 8)
                if state.signedOut { Text("Signed out").foregroundStyle(Color.muted) }
                chevron
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var addAccountRow: some View {
        Menu {
            ForEach(Provider.allCases) { provider in
                Button(provider.rawValue) { store.addAccount(provider: provider, name: "") }
            }
        } label: {
            HStack {
                Text("Add account…").foregroundStyle(Color.accentColor)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
    }
}

// MARK: - Shared

/// Chooses which service a settings page is about, when more than one service has an account.
private struct ServicePicker: View {
    @ObservedObject var store: UsageStore
    @Binding var chosen: Provider?

    var providers: [Provider] { Provider.allCases.filter { provider in store.accounts.contains { $0.provider == provider } } }
    var current: Provider { chosen.flatMap { providers.contains($0) ? $0 : nil } ?? store.selected?.provider ?? providers.first ?? .claude }

    var body: some View {
        if providers.count > 1 {
            SlidingSegmented(items: providers, selection: Binding(get: { current }, set: { chosen = $0 }), label: \.rawValue)
        }
    }
}

private func sectionTitle(_ text: String) -> some View {
    Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(Color.muted)
}

private func hint(_ text: String) -> some View {
    Text(text).font(.system(size: 11)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
}

// MARK: - Menu bar

private struct MenuBarStylePage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MenuBarStylePicker(store: store)
            if store.menuBarStyle.usesTextOptions {
                if store.accounts.contains(where: { $0.provider == .claude }) {
                    Toggle("Show usage %", isOn: $store.showsSessionPercent)
                }
                Toggle("Show reset time next to the rings", isOn: $store.showsCountdown)
            } else {
                hint("Pace delta and Ticker show their own numbers, for the limit on the outer ring.")
            }
            if store.accounts.count > 1 {
                Toggle("Show the busiest account", isOn: $store.menuBarShowsHighest)
            }
        }
        .toggleStyle(WrappingToggleStyle())
    }
}

/// Choose any mix of accounts and model groups to show as rings in the menu bar. At least one stays on, and each
/// gets a color that shows under it in the menu bar once there is more than one.
private struct MenuBarRingsPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let slots = store.ringSlots
        VStack(alignment: .leading, spacing: 8) {
            if slots.count > 1 {
                ForEach(slots) { slot in
                    let r = store.rings(for: slot)
                    let shown = store.isRingShown(slot)
                    HStack(spacing: 6) {
                        Toggle(isOn: Binding(get: { shown }, set: { store.setRing(slot, shown: $0) })) {
                            HStack(spacing: 6) {
                                RingsView(outer: r.outer, inner: r.inner, palette: store.palette(for: slot.account.provider), lineWidth: 3, gap: 2)
                                    .frame(width: 22, height: 22)
                                Text(slot.title).lineLimit(2)
                            }
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                        }
                        .disabled(store.isLastRing(slot) || (!shown && store.shownRingSlots.count >= UsageStore.maxMenuBarRings))
                        .help(store.isLastRing(slot) ? "The menu bar always keeps at least one ring"
                              : (!shown && store.shownRingSlots.count >= UsageStore.maxMenuBarRings) ? "Turn off a ring first; the menu bar shows up to \(UsageStore.maxMenuBarRings)" : "")
                        if shown { colorMenu(slot) }
                    }
                }
                hint("Pick a color for each ring and it shows under that ring in the menu bar, so you can tell them apart. At least one ring always stays on, up to \(UsageStore.maxMenuBarRings).")
            } else {
                hint("Add another account to show more than one pair of rings in the menu bar.")
            }
            let choosers = store.accounts.compactMap { account in
                store.state(account.id).usage.flatMap { $0.choices.count >= 2 ? (account, $0) : nil }
            }
            if !choosers.isEmpty {
                sectionTitle("What the rings show").padding(.top, 6)
                ForEach(choosers, id: \.0.id) { account, usage in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.label).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        RingLimitPicker(store: store, account: account, usage: usage)
                    }
                }
            }
            hint("Outer ring is the 5-hour limit and inner ring the weekly limit, unless you choose others for a Claude account (such as Fable).")
        }
        .toggleStyle(WrappingToggleStyle())
    }

    private static func swatchImage(_ hex: String) -> NSImage {
        let image = NSImage(size: NSSize(width: 26, height: 14), flipped: false) { rect in
            let pill = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 3), xRadius: 4, yRadius: 4)
            NSColor(hex: hex).setFill()
            pill.fill()
            NSColor.gray.withAlphaComponent(0.7).setStroke()
            pill.lineWidth = 0.75
            pill.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }

    private func colorMenu(_ slot: RingSlot) -> some View {
        let hex = store.ringTagHex(slot)
        return Menu {
            ForEach(UsageStore.ringTagSwatches, id: \.hex) { swatch in
                Button {
                    store.setRingTag(slot, hex: swatch.hex)
                } label: {
                    Label(swatch.name, systemImage: swatch.hex == hex ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        } label: {
            // A menu label only draws text and images, so the swatch is a small drawn image rather than a shape.
            Image(nsImage: Self.swatchImage(hex))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Color shown under this ring in the menu bar")
        .accessibilityLabel("Color shown under \(slot.title) in the menu bar")
    }
}

// MARK: - Alerts and colors

private struct AlertsPage: View {
    @ObservedObject var store: UsageStore
    @State private var chosen: Provider?

    private static let thresholdChoices = [50, 60, 70, 75, 80, 85, 90, 95, 100]

    var body: some View {
        let provider = ServicePicker(store: store, chosen: $chosen).current
        let alerts = store.alertsBinding(provider)
        VStack(alignment: .leading, spacing: 10) {
            ServicePicker(store: store, chosen: $chosen)
            sectionTitle("\(provider.rawValue) alerts")
            VStack(alignment: .leading, spacing: 4) {
                Text("Warn me at")
                HStack {
                    ForEach(alerts.wrappedValue.thresholds.sorted(), id: \.self) { value in
                        Button { alerts.wrappedValue.thresholds.removeAll { $0 == value } } label: {
                            Text("\(value)% ✕").font(.system(size: 11)).lineLimit(1).fixedSize()
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                    Menu("+") {
                        ForEach(Self.thresholdChoices.filter { !alerts.wrappedValue.thresholds.contains($0) }, id: \.self) { value in
                            Button("\(value)%") { alerts.wrappedValue.thresholds.append(value) }
                        }
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                    Spacer(minLength: 0)
                }
            }
            Toggle("Tell me when my limit resets", isOn: alerts.notifyOnReset)
            Toggle("Only alert for the short limit", isOn: alerts.shortOnly)
        }
        .toggleStyle(WrappingToggleStyle())
    }
}

private struct ColorsPage: View {
    @ObservedObject var store: UsageStore
    @State private var chosen: Provider?

    var body: some View {
        let provider = ServicePicker(store: store, chosen: $chosen).current
        let palette = store.paletteBinding(provider)
        VStack(alignment: .leading, spacing: 10) {
            ServicePicker(store: store, chosen: $chosen)
            sectionTitle("\(provider.rawValue) rings and meters")
            swatchRow("Outer ring", selection: palette.outer)
            swatchRow("Inner ring", selection: palette.inner)
            hint("They turn orange, then red, as the limit fills. The widget uses the same colors.")
        }
    }

    private func swatchRow(_ title: String, selection: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(title).frame(width: 74, alignment: .leading)
            ForEach(RingPalette.swatches, id: \.hex) { swatch in
                Button { selection.wrappedValue = swatch.hex } label: {
                    Circle().fill(Color(nsColor: NSColor(hex: swatch.hex))).frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Color.primary, lineWidth: selection.wrappedValue == swatch.hex ? 2 : 0).padding(-3))
                }
                .buttonStyle(.plain)
                .help(swatch.name)
                .accessibilityLabel("\(title) \(swatch.name)")
                .accessibilityAddTraits(selection.wrappedValue == swatch.hex ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Account

private struct AccountPage: View {
    @ObservedObject var store: UsageStore
    let accountID: UUID
    var done: () -> Void
    @State private var confirmsRemove = false

    var body: some View {
        if let account = store.accounts.first(where: { $0.id == accountID }) {
            let state = store.state(account.id)
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Nickname")
                    TextField(account.provider.rawValue, text: Binding(
                        get: { account.name },
                        set: { store.rename(account, to: $0) }))
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle(account.provider.rawValue)
                    if store.readsGeminiApp(account) {
                        hint("Usage comes from the Gemini app on this Mac, so there's nothing to sign in to here.")
                    } else if state.signedOut {
                        Button("Sign in") { store.signIn(account) }
                    } else {
                        Button("Sign out") { store.signOut(account) }
                    }
                }
                Divider()
                if confirmsRemove {
                    hint("Remove \(account.label) from Pacer? Its streaks are erased. You can add it again later.")
                    HStack {
                        Button("Remove", role: .destructive) {
                            store.removeAccount(account)
                            done()
                        }
                        Button("Cancel") { confirmsRemove = false }
                    }
                } else {
                    Button("Remove account…") { confirmsRemove = true }
                        .buttonStyle(.link).foregroundStyle(.red)
                }
            }
        }
    }
}
