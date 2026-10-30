import Charts
import SwiftUI

struct PanelView: View {
    @ObservedObject var store: UsageStore
    @State private var page = Page.overview

    enum Page: String, CaseIterable, Identifiable {
        case overview = "Overview", history = "History", settings = "Settings"
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if store.accounts.isEmpty {
                WelcomeView(store: store)
            } else {
                VStack(spacing: 12) {
                    AccountChips(store: store)
                    Picker("", selection: $page) {
                        ForEach(Page.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    switch page {
                    case .overview: OverviewPage(store: store)
                    case .history: HistoryPage(store: store)
                    case .settings: SettingsPage(store: store)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 320)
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
            VStack(spacing: 4) {
                Text("Welcome to Pacer").font(.system(size: 17, weight: .medium))
                Text("Choose a service to sign in to. You can add more later.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 8) {
                ForEach(Provider.allCases) { provider in
                    Button { store.addAccount(provider: provider, name: "") } label: {
                        Text(provider.needsSignIn ? "Sign in with \(provider.rawValue)" : "Use the Gemini App").frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                }
            }
            Button("Quit Pacer") { NSApplication.shared.terminate(nil) }.buttonStyle(.link).font(.system(size: 12))
        }
        .padding(.vertical, 6)
    }
}

struct AccountChips: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.accounts) { account in
                    let selected = account.id == store.selectedID
                    Button { store.select(account.id) } label: {
                        Text(account.label)
                            .lineLimit(1)
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.clear))
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Menu {
                    ForEach(Provider.allCases) { provider in
                        Button(provider.rawValue) { store.addAccount(provider: provider, name: "") }
                    }
                } label: {
                    Image(systemName: "plus").font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderlessButton).fixedSize()
                .help("Add an account")
            }
        }
    }
}

struct OverviewPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let account = store.selected ?? store.accounts[0]
        let state = store.selectedState
        VStack(spacing: 12) {
            if state.signedOut {
                VStack(spacing: 8) {
                    Text("Sign in to \(account.provider.rawValue) to see your usage.").multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Button("Sign In…") { store.signIn(account) }
                }
                .frame(maxWidth: .infinity, minHeight: 150)
            } else if let usage = state.usage {
                if usage.groups.count > 1 {
                    Picker("Rings show", selection: Binding(get: { usage.group ?? "" }, set: { store.setGeminiGroup(account, to: $0) })) {
                        ForEach(usage.groups, id: \.name) { Text($0.name).tag($0.name) }
                    }
                }
                ZStack {
                    RingsView(outer: usage.short?.percent, inner: usage.long?.percent, palette: store.palette(for: account.provider))
                    if let reset = usage.primary?.resetsAt {
                        VStack(spacing: 0) {
                            Text(UsageStore.countdown(until: reset, from: store.now)).font(.system(size: 20, weight: .medium))
                            Text("until reset").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 150, height: 150)

                if usage.groups.count > 1 {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(usage.groups, id: \.name) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.name).font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(group.name == usage.group ? Color.primary : Color.secondary)
                                ForEach(group.rows, id: \.title) { row in
                                    HStack {
                                        Circle().fill(levelColor(row.percent, base: row.windowSeconds == 7 * 86_400 && group.rows.count > 1
                                                                 ? store.palette(for: account.provider).innerColor
                                                                 : store.palette(for: account.provider).outerColor))
                                            .frame(width: 8, height: 8)
                                        Text(row.title)
                                        Spacer()
                                        Text("\(Int(row.percent.rounded()))%").fontWeight(.medium)
                                        if let reset = row.resetsAt {
                                            Text(UsageStore.countdown(until: reset, from: store.now))
                                                .foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
                                        }
                                    }
                                    .font(.system(size: 13))
                                }
                            }
                        }
                    }
                } else {
                VStack(spacing: 6) {
                    ForEach(usage.rows, id: \.title) { row in
                        HStack {
                            Circle().fill(levelColor(row.percent, base: row.title == usage.long?.title && usage.short != nil
                                                     ? store.palette(for: account.provider).innerColor
                                                     : store.palette(for: account.provider).outerColor)).frame(width: 8, height: 8)
                            Text(row.title)
                            Spacer()
                            Text("\(Int(row.percent.rounded()))%").fontWeight(.medium)
                        }
                        .font(.system(size: 13))
                    }
                }
                }
                PaceView(row: usage.short, now: store.now)
                PaceView(row: usage.short == nil ? nil : usage.long, now: store.now, compact: true)
                if usage.short == nil { PaceView(row: usage.long, now: store.now) }
            } else {
                VStack(spacing: 6) {
                    if let error = state.errorMessage { Text(error).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) } else { ProgressView() }
                }
                .frame(maxWidth: .infinity, minHeight: 150)
            }
            HStack {
                if let error = state.errorMessage, state.usage != nil { Text(error).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                else if let updated = state.lastUpdated { Text("Updated \(updated.formatted(date: .omitted, time: .shortened))") }
                Spacer()
                Button("Refresh") { store.refreshNow() }.buttonStyle(.link)
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
    }
}

struct PaceView: View {
    var row: LimitRow?
    var now: Date
    var compact = false

    var body: some View {
        if let row, let pace = PaceResult.evaluate(row, now: now) {
            if compact {
                Text("\(row.title): " + (pace.runsOutBeforeReset ? "ahead of pace" : "on pace") + ", resets in \(UsageStore.countdown(until: pace.resetsAt, from: now))")
                    .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else if pace.runsOutBeforeReset, let hit = pace.projectedHit, let early = pace.minutesEarly(now: now) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "flame")
                    Text("At this rate you'll hit your limit in about \(UsageStore.countdown(until: hit, from: now)), \(early) minutes before the reset.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 12))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.18)))
            } else {
                Text("On pace. An even pace would be \(Int(pace.expectedPercent.rounded()))% by now.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct HistoryPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let peaks = HistoryStore.dailyPeaks(store.historySamples, account: store.selected?.id ?? UUID(), now: store.now)
        let summary = HistoryStore.summary(peaks)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Last 7 days").font(.system(size: 14, weight: .medium))
                Spacer()
                Text("Peak usage per day").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if peaks.allSatisfy({ $0.peak == nil }) {
                Text("History starts building now. Check back after a day of use.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(peaks) { day in
                    if let peak = day.peak {
                        BarMark(x: .value("Day", day.date, unit: .day), y: .value("Peak", peak))
                            .foregroundStyle(levelColor(peak))
                            .cornerRadius(3)
                    }
                    RuleMark(y: .value("Limit", 100)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3]))
                }
                .chartYScale(domain: 0...100)
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated)) } }
                .frame(height: 130)
                HStack(spacing: 8) {
                    statTile("Hit limit", summary.hitLimitDays == 1 ? "1 day" : "\(summary.hitLimitDays) days")
                    statTile("Busiest day", summary.busiestDay.map { $0.formatted(.dateTime.weekday(.wide)) } ?? "None")
                }
            }
        }
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 15, weight: .medium))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }
}

struct SettingsPage: View {
    @ObservedObject var store: UsageStore
    @State private var addingName = ""
    @State private var showsAdd = false

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(version) (\($0))" } ?? version
    }

    private static let thresholdChoices = [50, 60, 70, 75, 80, 85, 90, 95, 100]

    var body: some View {
        let provider = store.selected?.provider ?? .claude
        let alerts = store.alertsBinding(provider)
        let palette = store.paletteBinding(provider)
        VStack(alignment: .leading, spacing: 12) {
            section("\(provider.rawValue) rings") {
                swatchRow("Outer ring", selection: palette.outer)
                swatchRow("Inner ring", selection: palette.inner)
                Text("Rings turn orange, then red, as the limit fills.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            section("\(provider.rawValue) alerts") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Warn me at")
                    HStack {
                        ForEach(alerts.wrappedValue.thresholds.sorted(), id: \.self) { value in
                            Button { alerts.wrappedValue.thresholds.removeAll { $0 == value } } label: {
                                Text("\(value)% ✕").font(.system(size: 11)).lineLimit(1).fixedSize()
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.18)))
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
            section("Menu bar") {
                if provider == .claude {
                    Toggle("Show usage %", isOn: $store.showsSessionPercent)
                }
                Toggle("Show reset time next to the rings", isOn: $store.showsCountdown)
                if store.showsCountdown || (provider == .claude && store.showsSessionPercent) {
                    HStack {
                        Text("Text shows")
                        Picker("", selection: $store.menuBarWindow) {
                            ForEach(MenuBarWindow.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                        Spacer(minLength: 0)
                    }
                }
                if store.accounts.count > 1 {
                    Toggle("Show the busiest account", isOn: $store.menuBarShowsHighest)
                }
                Toggle("Launch at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
            }
            section("\(provider.rawValue) accounts") {
                ForEach(store.accounts.filter { $0.provider == provider }) { account in
                    HStack {
                        TextField(account.provider.rawValue, text: Binding(
                            get: { account.name },
                            set: { store.rename(account, to: $0) }))
                            .textFieldStyle(.roundedBorder)
                        Spacer(minLength: 4)
                        if !provider.needsSignIn {
                        } else if store.state(account.id).signedOut {
                            Button("Sign in") { store.signIn(account) }.buttonStyle(.link).fixedSize()
                        } else {
                            Button("Sign out") { store.signOut(account) }.buttonStyle(.link).fixedSize()
                        }
                        Button("Remove") { store.removeAccount(account) }.buttonStyle(.link).foregroundStyle(.red).fixedSize()
                    }
                }
                if showsAdd {
                    HStack {
                        TextField("Nickname, e.g. Work", text: $addingName).textFieldStyle(.roundedBorder)
                        Button("Add") {
                            store.addAccount(provider: provider, name: addingName)
                            addingName = ""
                            showsAdd = false
                        }
                    }
                } else {
                    Button("Add \(provider.rawValue) account…") { showsAdd = true }.buttonStyle(.link)
                }
            }
            HStack {
                Text("Pacer \(Self.versionText) · Brawley Developments").font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Quit Pacer") { NSApplication.shared.terminate(nil) }.fixedSize()
            }
        }
        .font(.system(size: 13))
        .toggleStyle(WrappingToggleStyle())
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
            }
            Spacer(minLength: 0)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            content()
        }
    }
}

/// A checkbox whose label wraps onto extra lines instead of being cut off with "...".
struct WrappingToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? Color.accentColor : Color.secondary)
                configuration.label.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
