// Renders Pacer's own views with sample data into PNGs for the docs. scripts/make_docs.sh compiles this as
// main.swift together with copies of the app's sources (see patch_sources.py). Usage: shots <output folder>
import AppKit
import SwiftUI

/// Which page/tab the next rendered panel opens on (patched into copies of the views).
enum Shot {
    static var screen = PanelView.Screen.home
    static var expansion = HomeView.Expansion.auto
    static var days = 7
    static var picked: Date? = nil
    static var section = DetailsView.DetailSection.history
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
let now = Date()
let cal = Calendar.current

func row(_ title: String, _ percent: Double, resetIn: TimeInterval, window: Double) -> LimitRow {
    LimitRow(title: title, percent: percent, resetsAt: now.addingTimeInterval(resetIn), windowSeconds: window)
}
let h: TimeInterval = 3600, d: TimeInterval = 86_400
func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

/// The dark menu bar panel the app shows its content in.
struct PanelChrome<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.16)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .padding(10)
    }
}

@MainActor
final class Harness {
    var windows: [NSWindow] = []

    func makeStore(selected: Int) -> UsageStore {
        let store = UsageStore()
        let claude = Account(provider: .claude, name: "Claude Work", storeID: nil)
        let gpt = Account(provider: .chatgpt, name: "", storeID: nil)
        let gemini = Account(provider: .gemini, name: "", storeID: nil, geminiGroup: "Gemini Models")
        store.accounts = [claude, gpt, gemini]
        store.selectedID = store.accounts[selected].id
        store.now = now
        store.launchAtLogin = true
        store.showsCountdown = true
        store.showsSessionPercent = true
        store.pulseNearLimit = true
        store.menuBarStyle = .rings
        store.menuBarRingKeys = []
        store.menuBarRingColors = [:]

        // Claude: 5-hour session 2h 51m in, running hot; weekly on pace.
        var c = AccountState()
        // Built from a sample usage feed, so the Fable limit and the ring choice show as they do in the app.
        let claudeFeed = """
        {"five_hour": {"utilization": 72, "resets_at": "\(iso(now.addingTimeInterval(2 * h + 9 * 60)))"},
         "seven_day": {"utilization": 38, "resets_at": "\(iso(now.addingTimeInterval(3 * d + 6 * h)))"},
         "seven_day_sonnet": {"utilization": 21, "resets_at": "\(iso(now.addingTimeInterval(3 * d + 6 * h)))"},
         "limits": [{"group": "weekly", "kind": "weekly_scoped", "percent": 54,
                     "resets_at": "\(iso(now.addingTimeInterval(3 * d + 6 * h)))",
                     "scope": {"model": {"display_name": "Fable", "id": null}, "surface": null}}]}
        """
        c.usage = try? UsageSnapshot.parse(.claude, body: claudeFeed)
        c.lastUpdated = now
        var g = AccountState()
        g.usage = UsageSnapshot(short: row("5-hour session", 88, resetIn: 1 * h + 40 * 60, window: 5 * h),
                                long: row("Weekly", 64, resetIn: 2 * d + 4 * h, window: 7 * d))
        g.lastUpdated = now
        var m = AccountState()
        var gem = UsageSnapshot(short: row("5-hour limit", 18, resetIn: 3 * h + 20 * 60, window: 5 * h),
                                long: row("Weekly limit", 31, resetIn: 4 * d + 2 * h, window: 7 * d))
        gem.groups = [LimitGroup(name: "Gemini Models", rows: [gem.short!, gem.long!]),
                      LimitGroup(name: "Claude and GPT models", rows: [row("5-hour limit", 6, resetIn: 3 * h + 20 * 60, window: 5 * h),
                                                                       row("Weekly limit", 12, resetIn: 4 * d + 2 * h, window: 7 * d)]),
                      LimitGroup(name: "Gemini 4 Argon", rows: [row("5-hour limit", 44, resetIn: 2 * h + 5 * 60, window: 5 * h),
                                                                row("Weekly limit", 27, resetIn: 4 * d + 2 * h, window: 7 * d)])]
        gem.group = "Gemini Models"
        m.usage = gem
        m.lastUpdated = now
        store.states = [claude.id: c, gpt.id: g, gemini.id: m]

        // 30 days of history for the Claude account: daily peaks with a few busy days.
        let peaks: [Double] = [34, 52, 61, 0, 18, 77, 100, 45, 39, 66, 82, 23, 0, 57, 71, 94, 48, 30, 100, 62,
                               41, 0, 27, 69, 88, 54, 35, 100, 63, 72]
        let today = cal.startOfDay(for: now)
        var samples: [HistorySample] = []
        for (i, peak) in peaks.enumerated() where peak > 0 {
            let day = cal.date(byAdding: .day, value: i - (peaks.count - 1), to: today)!
            let t = day.addingTimeInterval(15 * h).timeIntervalSince1970
            samples.append(HistorySample(t: t, account: claude.id, short: peak, long: nil))
        }
        // The last 12 hours, climbing, for the Sparkline style.
        let climb: [Double] = [4, 7, 9, 14, 18, 25, 31, 38, 46, 55, 63, 70]
        for (i, percent) in climb.enumerated() {
            samples.append(HistorySample(t: now.timeIntervalSince1970 - Double(climb.count - i) * h * 0.95, account: claude.id, short: percent, long: nil))
        }
        store.historySamples = samples

        // The last 10 finished weeks for the Claude account: a limit hit, then 5 weeks without one.
        let thisWeek = Streaks.weekStart(for: now)
        let weeklyPeaks: [Double] = [62, 71, 88, 55, 100, 68, 47, 91, 73, 60]
        StreakStore.shared.file.weeks[claude.id.uuidString] = weeklyPeaks.enumerated().map { i, peak in
            WeekPeak(weekStart: Streaks.addWeeks(i - weeklyPeaks.count, to: thisWeek).timeIntervalSince1970, longPeak: peak, shortPeak: 80)
        } + [WeekPeak(weekStart: thisWeek.timeIntervalSince1970, longPeak: 38, shortPeak: 72)]
        return store
    }

    func capture<V: View>(_ name: String, width: CGFloat? = nil, _ view: V) {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark))
        host.appearance = NSAppearance(named: .darkAqua)
        let size = host.fittingSize
        host.frame = NSRect(x: 0, y: 0, width: width ?? size.width, height: size.height)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderFrontRegardless()
        windows.append(window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent(name + ".png"))
            print("wrote", name, Int(host.bounds.width), "x", Int(host.bounds.height))
        }
    }

    /// `open` is the row to open on the main screen (an account index), or nil for the default (the one needing attention).
    func panel(_ name: String, selected: Int = 0, screen: PanelView.Screen = .home, open: Int? = nil, closed: Bool = false,
               days: Int = 7, picked: Date? = nil, section: DetailsView.DetailSection = .history,
               configure: (UsageStore) -> Void = { _ in }) {
        Shot.screen = screen; Shot.days = days; Shot.picked = picked; Shot.section = section
        let store = makeStore(selected: selected)
        configure(store)
        Shot.expansion = closed ? .none : open.map { .account(store.accounts[$0].id) } ?? .auto
        capture(name, PanelChrome { PanelView(store: store) })
    }

    /// A strip of dark menu bar with `item` highlighted between the usual neighbours.
    func menuBarStrip<V: View>(_ item: V) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "wifi"); Image(systemName: "battery.75percent")
            item
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.18)))
            Text(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
        }
        .font(.system(size: 13)).foregroundStyle(.white)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .background(Color(white: 0.12))
    }

    /// Shows the first few ring pairs in the menu bar, each with its color bar.
    func pickRings(_ store: UsageStore) {
        for slot in store.ringSlots.prefix(3) { store.setRing(slot, shown: true) }
    }

    func run() {
        // Menu bar item: the rings plus the optional text, on a dark menu bar strip.
        let store = makeStore(selected: 0)
        capture("menubar", menuBarStrip(MenuBarStyleLabel(store: store, style: .rings)))

        let multi = makeStore(selected: 0)
        pickRings(multi)
        multi.showsCountdown = false
        multi.showsSessionPercent = false
        capture("menubar-multi", menuBarStrip(MenuBarStyleLabel(store: multi, style: .rings)))

        // Every style, with the same accounts.
        let styled = makeStore(selected: 0)
        styled.showsCountdown = false
        styled.showsSessionPercent = false
        capture("menubar-styles", Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 9) {
            ForEach(MenuBarStyle.allCases) { style in
                GridRow {
                    Text(style.label).foregroundStyle(.white.opacity(0.75))
                    MenuBarStyleLabel(store: styled, style: style, preview: true)
                }
            }
        }
        .font(.system(size: 13)).foregroundStyle(.white)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Color(white: 0.12)))

        let empty = UsageStore()
        empty.accounts = []
        capture("welcome", PanelChrome { PanelView(store: empty) })

        panel("home")
        panel("home-claude", open: 0)
        panel("home-gemini", selected: 2, open: 2)
        panel("home-closed", closed: true)
        // Other states of the main screen: nothing at risk, one account locked out, one signed out.
        panel("home-quiet") { store in
            func usage(_ s: Double, _ l: Double) -> UsageSnapshot {
                UsageSnapshot(short: row("5-hour session", s, resetIn: 2 * h + 9 * 60, window: 5 * h), long: row("Weekly", l, resetIn: 3 * d + 6 * h, window: 7 * d))
            }
            for (i, pair) in [(22.0, 18.0), (30.0, 24.0), (12.0, 40.0)].enumerated() {
                store.states[store.accounts[i].id]?.usage = usage(pair.0, pair.1)
            }
        }
        panel("home-locked") { store in
            store.states[store.accounts[1].id]?.usage = UsageSnapshot(short: row("5-hour session", 100, resetIn: 1 * h + 40 * 60, window: 5 * h),
                                                                      long: row("Weekly", 64, resetIn: 2 * d + 4 * h, window: 7 * d))
        }
        panel("home-signedout") { store in
            store.states[store.accounts[1].id] = AccountState(usage: nil, lastUpdated: nil, errorMessage: "Signed out", signedOut: true)
        }
        let picked = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))
        panel("details-history-7d", screen: .details, picked: picked)
        panel("details-history-30d", screen: .details, days: 30)
        panel("details-plan", screen: .details, section: .plan)
        panel("details-streaks", screen: .details, section: .streaks)
        panel("settings", screen: .settings(nil))
        panel("settings-menubar", screen: .settings(.menuBar))
        panel("settings-rings", screen: .settings(.rings), configure: pickRings)
        panel("settings-alerts", screen: .settings(.alerts))
        panel("settings-colors", screen: .settings(.colors))
        panel("settings-account", screen: .settings(nil)) { store in Shot.screen = .settings(.account(store.accounts[0].id)) }
        panel("settings-about", screen: .settings(.about))

        // Widget: same views as the widget extension, on a widget-sized tile.
        let accounts: [WidgetAccount] = store.accounts.map { a in
            let s = store.state(a.id)
            func lim(_ r: LimitRow?) -> WidgetLimit? { r.map { WidgetLimit(title: $0.title, percent: $0.percent, resetsAt: $0.resetsAt) } }
            return WidgetAccount(id: a.id, label: a.label, short: lim(s.usage?.short), long: lim(s.usage?.long),
                                 signedOut: false, palette: store.palette(for: a.provider))
        }
        func tile<V: View>(_ w: CGFloat, _ v: V) -> some View {
            v.padding(16).frame(width: w, height: 170)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(white: 0.2)))
                .padding(10)
        }
        capture("widget-small", tile(170, SmallView(account: accounts[0])))
        capture("widget-medium", tile(364, VStack(alignment: .leading, spacing: 10) {
            ForEach(accounts.prefix(3)) { a in
                BarRow(title: a.label, limit: a.short ?? a.long, base: a.palette?.outerColor ?? Level.defaultBase)
            }
            Spacer(minLength: 0)
        }))
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { exit(0) }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.appearance = NSAppearance(named: .darkAqua)
let harness = MainActor.assumeIsolated { Harness() }
DispatchQueue.main.async { MainActor.assumeIsolated { harness.run() } }
app.run()
