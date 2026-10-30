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
                    SlidingSegmented(items: Page.allCases, selection: $page, label: \.rawValue)
                    Group {
                        switch page {
                        case .overview: OverviewPage(store: store)
                        case .history: HistoryPage(store: store)
                        case .settings: SettingsPage(store: store)
                        }
                    }
                    .id(page)
                    .fadeIn()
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
                        Text("Sign in with \(provider.menuName)").frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                }
                Text("ChatGPT and Gemini support is still in beta testing.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Quit Pacer") { NSApplication.shared.terminate(nil) }.buttonStyle(.link).font(.system(size: 12))
        }
        .padding(.vertical, 6)
    }
}

struct AccountChips: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.accounts) { account in
                        let selected = account.id == store.selectedID
                        Button { store.select(account.id) } label: {
                            HStack(spacing: 5) {
                                Text(account.label).lineLimit(1)
                                if store.pulseNearLimit && store.isNearLimit(account) {
                                    Circle().fill(Color.red).frame(width: 6, height: 6)
                                }
                            }
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.clear))
                            .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Menu {
                ForEach(Provider.allCases) { provider in
                    Button(provider.menuName) { store.addAccount(provider: provider, name: "") }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.accentColor.opacity(0.18)))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Add an account")
        }
    }
}

struct OverviewPage: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        let account = store.selected ?? store.accounts[0]
        let state = store.selectedState
        VStack(spacing: 12) {
            if store.accounts.count > 1 { AccountGlance(store: store) }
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
                let shortPace = usage.short.flatMap { PaceResult.evaluate($0, now: store.now)?.expectedPercent }
                let longPace = usage.long.flatMap { PaceResult.evaluate($0, now: store.now)?.expectedPercent }
                ZStack {
                    RingsView(outer: usage.short?.percent, inner: usage.long?.percent, palette: store.palette(for: account.provider),
                              outerPace: shortPace, innerPace: longPace, pulses: store.pulseNearLimit)
                    if let reset = usage.primary?.resetsAt {
                        VStack(spacing: 0) {
                            Text(UsageStore.countdown(until: reset, from: store.now)).font(.system(size: 20, weight: .medium))
                            Text("until reset").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 150, height: 150)
                if shortPace != nil || longPace != nil {
                    Text("The tick on each ring marks an even pace right now.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }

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
            if account.provider.isBeta {
                Label("\(account.provider.rawValue) support is still in beta testing.", systemImage: "testtube.2")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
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
    @State private var days = 7
    @State private var picked: Date?

    var body: some View {
        let peaks = HistoryStore.dailyPeaks(store.historySamples, account: store.selected?.id ?? UUID(), days: days, now: store.now)
        let summary = HistoryStore.summary(peaks)
        let values = peaks.compactMap(\.peak)
        let average = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Last \(days) days").font(.system(size: 14, weight: .medium))
                Spacer()
                SlidingSegmented(items: [7, 30], selection: $days, label: { "\($0)d" }).frame(width: 92)
            }
            if peaks.allSatisfy({ $0.peak == nil }) {
                Text("History starts building now. Check back after a day of use.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(peaks) { day in
                        if let peak = day.peak {
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Peak", peak))
                                .foregroundStyle(levelColor(peak))
                                .cornerRadius(days == 7 ? 3 : 1.5)
                                .opacity(picked == nil || picked == day.date ? 1 : 0.4)
                        }
                    }
                    RuleMark(y: .value("Limit", 100)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3]))
                    if let average {
                        RuleMark(y: .value("Average", average))
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 3]))
                            // Kept inside the plot, so a high average doesn't need extra room above the 100 line.
                            .annotation(position: .top, alignment: .trailing, spacing: 2,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                Text("avg \(Int(average.rounded()))%").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 3)
                                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(nsColor: .windowBackgroundColor).opacity(0.85)))
                            }
                    }
                }
                .chartYScale(domain: 0...100)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: days == 7 ? 1 : 5)) { _ in
                        AxisValueLabel(format: days == 7 ? .dateTime.weekday(.abbreviated) : .dateTime.day())
                    }
                }
                .chartOverlay { proxy in
                    GeometryReader { geo in
                        Rectangle().fill(.clear).contentShape(Rectangle())
                            .onTapGesture { location in
                                guard let frame = proxy.plotFrame,
                                      let date = proxy.value(atX: location.x - geo[frame].origin.x, as: Date.self) else { return }
                                let day = Calendar.current.startOfDay(for: date)
                                guard peaks.contains(where: { $0.date == day && $0.peak != nil }) else { return }
                                withAnimation(.easeOut(duration: 0.15)) { picked = picked == day ? nil : day }
                            }
                    }
                }
                .frame(height: 144)
                HStack(spacing: 8) {
                    statTile("Hit limit", summary.hitLimitDays == 1 ? "1 day" : "\(summary.hitLimitDays) days")
                    statTile("Busiest day", summary.busiestDay.map { $0.formatted(days == 7 ? .dateTime.weekday(.wide) : .dateTime.month(.abbreviated).day()) } ?? "None")
                }
                if let day = peaks.first(where: { $0.date == picked }), let peak = day.peak {
                    let rounded = Int(peak.rounded())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Text("Peak \(rounded)%").font(.system(size: 15, weight: .medium))
                            Text(peak >= 99 ? "· hit your limit" : "· \(100 - rounded)% to spare").foregroundStyle(.secondary)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.14)))
                } else {
                    Text("Click a bar for that day's detail.")
                        .font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
        }
        .onChange(of: days) { picked = nil }
        .onChange(of: store.selectedID) { picked = nil }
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
    @State private var tab = SettingsTab.menuBar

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
            SettingsTabBar(selection: $tab)
            Group {
                switch tab {
                case .rings:
                    section("\(provider.rawValue) rings") {
                        swatchRow("Outer ring", selection: palette.outer)
                        swatchRow("Inner ring", selection: palette.inner)
                        Text("Rings turn orange, then red, as the limit fills.")
                            .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                case .alerts:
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
                case .menuBar:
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
                        Toggle("Pulse rings near the limit", isOn: $store.pulseNearLimit)
                        Toggle("Launch at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
                    }
                case .accounts:
                    section("\(provider.rawValue) accounts") {
                        ForEach(store.accounts.filter { $0.provider == provider }) { account in
                            HStack {
                                TextField(account.provider.rawValue, text: Binding(
                                    get: { account.name },
                                    set: { store.rename(account, to: $0) }))
                                    .textFieldStyle(.roundedBorder)
                                Spacer(minLength: 4)
                                if store.state(account.id).signedOut {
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
                }
            }
            .id(tab)
            .fadeIn()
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

enum SettingsTab: String, CaseIterable, Identifiable {
    case rings = "Rings", alerts = "Alerts", menuBar = "Menu bar", accounts = "Accounts"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .rings: "paintpalette"
        case .alerts: "bell"
        case .menuBar: "menubar.rectangle"
        case .accounts: "person"
        }
    }
}

/// The row of icon tabs at the top of Settings. The accent underline glides to the chosen tab.
struct SettingsTabBar: View {
    @Binding var selection: SettingsTab
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SettingsTab.allCases) { tab in
                let on = tab == selection
                Button { selection = tab } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.symbol).font(.system(size: 15))
                        Text(tab.rawValue).font(.system(size: 11, weight: on ? .semibold : .regular)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6).padding(.bottom, 6)
                    .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    .overlay(alignment: .bottom) {
                        if on {
                            Capsule().fill(Color.accentColor).frame(height: 2)
                                .matchedGeometryEffect(id: "underline", in: underline)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy(duration: 0.25), value: selection)
        .overlay(alignment: .bottom) { Divider() }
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
                        .foregroundStyle(on ? Color.primary : Color.secondary)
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

/// A row of small rings, one per account. Click one to switch to that account.
struct AccountGlance: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.accounts) { account in
                    let state = store.state(account.id)
                    let selected = account.id == store.selectedID
                    Button { store.select(account.id) } label: {
                        VStack(spacing: 3) {
                            RingsView(outer: state.usage?.short?.percent, inner: state.usage?.long?.percent,
                                      palette: store.palette(for: account.provider), lineWidth: 4, gap: 3)
                                .frame(width: 40, height: 40)
                                .opacity(state.signedOut ? 0.35 : 1)
                            Text(account.label)
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .lineLimit(1)
                                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                        }
                        .frame(minWidth: 58, maxWidth: 76)
                        .padding(.horizontal, 4).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(selected ? Color.accentColor.opacity(0.18) : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .help(account.provider.rawValue)
                }
            }
        }
    }
}

/// Fades a view in when it first appears. A page that replaces another takes its place at once, so the panel
/// never holds both pages at the same time.
struct FadeIn: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.18)) { shown = true } }
    }
}

extension View {
    func fadeIn() -> some View { modifier(FadeIn()) }
}
