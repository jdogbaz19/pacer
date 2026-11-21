import AppKit
import SwiftUI

/// The main screen: one line that says whether you're OK, then every account as a row, the one that needs attention
/// first. Tap a row to open its pace and extra limits in place.
struct HomeView: View {
    @ObservedObject var store: UsageStore
    var openDetails: () -> Void
    var openSettings: () -> Void
    @AppStorage("pacer.showsHeadroom") private var showsHeadroom = true
    @State private var expansion = Expansion.auto

    /// Which row is open. `auto` opens the one that needs attention most, until you choose.
    enum Expansion: Equatable { case auto, none, account(UUID) }

    var body: some View {
        let now = store.now
        let items = Urgency.rank(store.accounts.map {
            Urgency.item(account: $0, usage: store.state($0.id).usage, signedOut: store.state($0.id).signedOut,
                         error: store.state($0.id).errorMessage, now: now, history: store.historySamples)
        })
        let routed = Headroom.rank(store.accounts.map {
            Headroom.Candidate(account: $0, usage: store.state($0.id).usage, signedOut: store.state($0.id).signedOut)
        }, now: now, history: store.historySamples)
        let headroom = showsHeadroom && routed.ranked.count >= 2 ? routed : nil
        let hero = Urgency.hero(items: items, headroom: headroom, now: now)
        VStack(alignment: .leading, spacing: 8) {
            HeroView(hero: hero)
            VStack(spacing: 8) {
                ForEach(items) { item in
                    AccountRow(store: store, item: item, isOpen: isOpen(item, in: items),
                               recommended: headroom.flatMap { $0.best?.account.id == item.id && !($0.everythingTight && ($0.best?.isLockedNow ?? false)) } ?? false,
                               onToggle: { toggle(item) }, onDetails: {
                                   store.selectedID = item.id
                                   openDetails()
                               })
                }
            }
            .padding(.top, 2)
            footer
        }
    }

    private func isOpen(_ item: Urgency.Item, in items: [Urgency.Item]) -> Bool {
        switch expansion {
        case .auto: items.first?.id == item.id && item.hasUsage
        case .none: false
        case .account(let id): id == item.id
        }
    }

    private func toggle(_ item: Urgency.Item) {
        let items = Urgency.rank(store.accounts.map {
            Urgency.item(account: $0, usage: store.state($0.id).usage, signedOut: store.state($0.id).signedOut,
                         error: store.state($0.id).errorMessage, now: store.now, history: store.historySamples)
        })
        let wasOpen = isOpen(item, in: items)
        // No animation: the menu bar window follows every height change, so an animated one makes the panel judder.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            expansion = wasOpen ? .none : .account(item.id)
            store.selectedID = item.id
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let updated = store.accounts.compactMap({ store.state($0.id).lastUpdated }).max() {
                Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
            }
            Button("Refresh") { store.refreshNow() }
                .buttonStyle(.link).foregroundStyle(Color.accentColor)
            Spacer(minLength: 0)
            Menu {
                ForEach(Provider.allCases) { provider in
                    Button(provider.rawValue) { store.addAccount(provider: provider, name: "") }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Add an account")
            .accessibilityLabel("Add an account")
            Button(action: openSettings) {
                Image(systemName: "gearshape").font(.system(size: 13))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Settings")
            .accessibilityLabel("Settings")
        }
        .font(.system(size: 12))
        .foregroundStyle(Color.muted)
        .padding(.top, 2)
    }
}

/// The answer at the top: a colored dot and one sentence, with a second line for the rest.
struct HeroView: View {
    var hero: Urgency.Hero

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Circle().fill(hero.level < 60 ? levelColor(hero.level) : Color.levelText(hero.level)).frame(width: 9, height: 9).padding(.top, 6)
                Text(hero.headline)
                    .font(.system(size: 16, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = hero.detail {
                Text(detail)
                    .font(.system(size: 12)).foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One account: name, the percent that matters and when it resets, a meter for each limit with a tick at an even pace.
struct AccountRow: View {
    @ObservedObject var store: UsageStore
    let item: Urgency.Item
    let isOpen: Bool
    /// The account Pacer suggests using right now, which gets an "Open" button.
    let recommended: Bool
    var onToggle: () -> Void
    var onDetails: () -> Void

    private var account: Account { item.account }
    private var palette: RingPalette { store.palette(for: account.provider) }

    var body: some View {
        let state = store.state(account.id)
        VStack(alignment: .leading, spacing: 0) {
            if let usage = state.usage, !state.signedOut {
                Button(action: onToggle) { summary(usage, error: state.errorMessage) }
                    .buttonStyle(.plain)
                    .accessibilityHint(isOpen ? "Hides the details" : "Shows the details")
                if isOpen { detail(usage) }
            } else {
                unavailable(state)
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(isOpen ? 0.11 : 0.06)))
    }

    // MARK: Closed

    private func summary(_ usage: UsageSnapshot, error: String?) -> some View {
        let focused = usage.primary
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                nameLabel
                Spacer(minLength: 8)
                if let focused {
                    Text("\(Int(focused.percent.rounded()))%")
                        .font(.system(size: 15, weight: .bold)).monospacedDigit()
                        .foregroundStyle(Color.levelText(focused.percent))
                    if let reset = focused.resetsAt {
                        Text(UsageStore.countdown(until: reset, from: store.now))
                            .font(.system(size: 12)).monospacedDigit().foregroundStyle(Color.muted)
                            .help(reset > store.now ? "\(Self.windowName(focused)) resets \(Self.resetClockText(reset, now: store.now))" : "")
                    }
                }
            }
            VStack(spacing: 6) {
                // Claude shows every limit it reports (5-hour, weekly, each model's weekly); the others show the two ring limits.
                let rows = usage.choices.count >= 2 ? usage.choices : [usage.short, usage.long].compactMap { $0 }
                // A per-model limit (e.g. Fable) is labeled by name, which needs a wider label column.
                let labelWidth: CGFloat = rows.contains { $0.phrase != nil } ? 40 : 24
                ForEach(rows, id: \.title) { row in
                    let isShort = row.title == usage.short?.title || (row.windowSeconds ?? 5 * 3600) < 86_400
                    meter(row, base: barColor(row, usage, isShort: isShort), isShort: isShort, labelWidth: labelWidth)
                }
            }
            if let error {
                Text(error).font(.system(size: 11)).foregroundStyle(Color.warnText).fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(Rectangle())
    }

    /// A bar matches its ring's color; a limit no ring shows takes the color of its window (5-hour outer, longer inner).
    private func barColor(_ row: LimitRow, _ usage: UsageSnapshot, isShort: Bool) -> NSColor {
        if row.title == usage.short?.title { return palette.outerColor }
        if row.title == usage.long?.title { return usage.short == nil ? palette.outerColor : palette.innerColor }
        return isShort ? palette.outerColor : palette.innerColor
    }

    private var nameLabel: some View {
        Text(account.label).font(.system(size: 14, weight: .semibold)).lineLimit(1)
    }

    private func meter(_ row: LimitRow, base: NSColor, isShort: Bool, labelWidth: CGFloat = 24) -> some View {
        let expected = PaceResult.evaluate(row, now: store.now)?.expectedPercent
        return HStack(spacing: 8) {
            Text(Self.windowLabel(row, isShort: isShort))
                .font(.system(size: 11)).foregroundStyle(Color.muted)
                .lineLimit(1).frame(width: labelWidth, alignment: .leading)
            MeterBar(percent: row.percent, pace: expected, base: base)
            Text("\(Int(row.percent.rounded()))")
                .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                .foregroundStyle(Color.levelText(row.percent))
                .frame(width: 26, alignment: .trailing)
        }
        .help("\(row.title)" + (row.resetsAt.map { $0 > store.now ? ", resets \(Self.resetClockText($0, now: store.now))" : "" } ?? "") + ". The tick marks where an even pace would be right now.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(Int(row.percent.rounded())) percent used")
    }

    /// "5-hour window" for a short limit (from its length when known).
    static func windowName(_ row: LimitRow) -> String {
        guard let seconds = row.windowSeconds, seconds > 0 else { return "5-hour window" }
        return "\(Int((seconds / 3600).rounded()))-hour window"
    }

    /// The clock time a limit starts over: "at 11:40 PM", "tomorrow at 1:10 AM", or "Mon at 9:00 AM". Follows the
    /// Mac's 12- or 24-hour setting.
    static func resetClockText(_ reset: Date, now: Date, calendar: Calendar = .current) -> String {
        Urgency.clock(reset, now: now, calendar: calendar)
    }

    /// "5h", "7d", "30d": the length of the window.
    static func windowLabel(_ row: LimitRow, isShort: Bool) -> String {
        // "Weekly Fable" is labeled "Fable", so it isn't mistaken for the weekly (all models) limit.
        if row.phrase != nil, let model = row.title.split(separator: " ").dropFirst().first { return String(model) }
        guard let seconds = row.windowSeconds else { return isShort ? "5h" : "7d" }
        return seconds < 86_400 ? "\(Int((seconds / 3600).rounded()))h" : "\(Int((seconds / 86_400).rounded()))d"
    }

    // MARK: Open

    private func detail(_ usage: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().padding(.top, 9)
            PaceView(row: usage.short, now: store.now, history: store.historySamples, account: account.id, long: false)
            PaceView(row: usage.short == nil ? nil : usage.long, now: store.now, compact: true,
                     history: store.historySamples, account: account.id, long: true)
            if usage.short == nil {
                PaceView(row: usage.long, now: store.now, history: store.historySamples, account: account.id, long: true)
            }
            // Claude lists every limit as a bar (below), so its extras only show as text when there is no such list.
            if usage.choices.count < 2 && (!usage.extras.isEmpty || (usage.short == nil && usage.long == nil)) {
                VStack(spacing: 3) {
                    ForEach(usage.extras, id: \.title) { row in
                        HStack {
                            Text(row.title)
                            Spacer()
                            Text("\(Int(row.percent.rounded()))%").fontWeight(.medium).monospacedDigit()
                                .foregroundStyle(Color.levelText(row.percent))
                            if let reset = row.resetsAt {
                                Text(UsageStore.countdown(until: reset, from: store.now))
                                    .foregroundStyle(Color.muted).frame(width: 52, alignment: .trailing)
                            }
                        }
                    }
                }
                .font(.system(size: 12))
            }
            if usage.groups.count > 1 { groupList(usage) }
            HStack(spacing: 8) {
                Button("History & plan", action: onDetails)
                if recommended {
                    Button("Open \(account.label)") { open() }.lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .controlSize(.small)
        }
    }

    /// Gemini lists several groups of limits, each with a bar per limit. Choosing a group decides which one the
    /// meters and menu bar rings follow.
    private func groupList(_ usage: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("All limits").font(.system(size: 11)).foregroundStyle(Color.muted)
            ForEach(usage.groups, id: \.name) { group in
                let chosen = group.name == usage.group
                Button { store.setGeminiGroup(account, to: group.name) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                            .opacity(chosen ? 1 : 0).foregroundStyle(Color.accentColor).frame(width: 12)
                        Text(group.name).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 12, weight: chosen ? .semibold : .regular))
                    .padding(.top, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Follow this group in the meters and the menu bar")
                .accessibilityAddTraits(chosen ? .isSelected : [])
                ForEach(group.rows, id: \.title) { row in
                    let long = row.windowSeconds == 7 * 86_400
                    limitBar(row, label: Self.windowLabel(row, isShort: !long), base: long ? palette.innerColor : palette.outerColor,
                             tag: chosen ? (row.title == usage.short?.title ? "outer" : row.title == usage.long?.title ? "inner" : nil) : nil,
                             labelWidth: 62)
                        .padding(.leading, 18)
                }
            }
        }
    }

    /// One row of Gemini's "All limits" list: name (tagged "outer" or "inner" when a ring shows it), bar, percent and time to reset.
    private func limitBar(_ row: LimitRow, label: String, base: NSColor, tag: String?, labelWidth: CGFloat = 84) -> some View {
        let expected = PaceResult.evaluate(row, now: store.now)?.expectedPercent
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Text(label).font(.system(size: 11, weight: tag == nil ? .regular : .semibold))
                    .foregroundStyle(tag == nil ? Color.muted : Color.primary).lineLimit(1)
                if let tag {
                    Text(tag).font(.system(size: 9)).foregroundStyle(Color.muted)
                        .padding(.horizontal, 3).overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.muted.opacity(0.6), lineWidth: 0.5))
                }
            }
            .frame(width: labelWidth, alignment: .leading)
            MeterBar(percent: row.percent, pace: expected, base: base)
            Text("\(Int(row.percent.rounded()))")
                .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                .foregroundStyle(Color.levelText(row.percent))
                .frame(width: 24, alignment: .trailing)
            Text(row.resetsAt.map { UsageStore.countdown(until: $0, from: store.now) } ?? "")
                .font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.muted)
                .lineLimit(1).frame(width: 46, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(Int(row.percent.rounded())) percent used")
    }

    private func open() {
        if store.readsGeminiApp(account) {
            store.openGeminiApp(account)
        } else {
            NSWorkspace.shared.open(Headroom.webURL(for: account.provider))
        }
    }

    // MARK: Nothing to show

    @ViewBuilder private func unavailable(_ state: AccountState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                nameLabel
                Spacer(minLength: 8)
                if state.signedOut {
                    Button("Sign In…") { store.signIn(account) }.controlSize(.small)
                } else if state.errorMessage == nil {
                    ProgressView().controlSize(.small)
                }
            }
            if state.signedOut {
                EmptyView()
            } else if let error = state.errorMessage {
                Text(error).font(.system(size: 12)).foregroundStyle(Color.warnText).fixedSize(horizontal: false, vertical: true)
                if store.readsGeminiApp(account) {
                    Button("Open Gemini") { store.openGeminiApp(account) }.controlSize(.small)
                }
            }
        }
    }
}

/// Claude: which limit each ring shows (e.g. Fable on the outer ring and the weekly limit inside). Follows through to
/// the menu bar, the meters, pace, alerts and the widget.
struct RingLimitPicker: View {
    @ObservedObject var store: UsageStore
    let account: Account
    let usage: UsageSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            menu("Outer", ring: .outer, current: usage.short)
            menu("Inner", ring: .inner, current: usage.long)
        }
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func menu(_ name: String, ring: UsageStore.Ring, current: LimitRow?) -> some View {
        HStack(spacing: 6) {
            Text("\(name) ring").foregroundStyle(Color.muted).frame(width: 70, alignment: .leading)
            picker(name, ring: ring, current: current)
            Spacer(minLength: 0)
        }
    }

    private func picker(_ name: String, ring: UsageStore.Ring, current: LimitRow?) -> some View {
        Menu {
            ForEach(usage.choices, id: \.title) { row in
                Toggle(row.title, isOn: Binding(
                    get: { row.key == current?.key },
                    set: { _ in if let key = row.key { store.setRingLimit(account, ring: ring, to: key) } }))
            }
        } label: {
            Text(current?.title ?? "None").lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Choose which limit the \(name.lowercased()) ring shows")
    }
}

/// A thin bar for one limit: the fill is the percent used, in the ring's color until 60%, then orange, then red.
/// The tick marks where an even pace would be right now.
struct MeterBar: View {
    var percent: Double
    var pace: Double?
    var base: NSColor

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.14)).frame(height: 6)
                Capsule().fill(levelColor(percent, base: base))
                    .frame(width: max(percent > 0 ? 6 : 0, width * min(max(percent, 0), 100) / 100), height: 6)
                if let pace {
                    Capsule().fill(Color.primary.opacity(0.85))
                        .frame(width: 2.5, height: 12)
                        .offset(x: min(max(width * pace / 100 - 1.25, 0), width - 2.5))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 12)
    }
}

struct PaceView: View {
    var row: LimitRow?
    var now: Date
    var compact = false
    /// The store's history, so the forecast uses the recent rate (see `PaceResult.evaluate`).
    var history: [HistorySample] = []
    var account: UUID?
    var long = false

    private func evaluate(_ row: LimitRow) -> PaceResult? {
        guard let account else { return PaceResult.evaluate(row, now: now) }
        return PaceResult.evaluate(row, now: now, history: history, account: account, long: long)
    }

    /// "resets in 3d 6h", or "resets now" once the reset time has come.
    static func resetsPhrase(_ reset: Date, now: Date) -> String {
        reset > now ? "resets in \(UsageStore.countdown(until: reset, from: now))" : "resets now"
    }

    var body: some View {
        if let row, let pace = evaluate(row) {
            if compact {
                Text("\(row.title): " + (pace.runsOutBeforeReset ? "ahead of pace" : "on pace"))
                    .font(.system(size: 12)).foregroundStyle(Color.muted).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else if pace.runsOutBeforeReset, let hit = pace.projectedHit {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "flame")
                    Text(row.percent >= 100
                         ? "You've used all of this limit. It resets in \(Urgency.span(until: pace.resetsAt, from: now))."
                         : "At this rate you'll hit this limit in about \(Urgency.span(until: hit, from: now)). It resets \(Urgency.clock(pace.resetsAt, now: now)).")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: 12))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.18)))
            } else {
                Text("On pace (even pace: \(Int(pace.expectedPercent.rounded()))%)")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
