// Renders Pacer's own views with sample data into PNGs for the docs. scripts/make_docs.sh compiles this as
// main.swift together with copies of the app's sources (see patch_sources.py). Usage: shots <output folder>
import AppKit
import SwiftUI

/// Which page/tab the next rendered panel opens on (patched into copies of the views).
enum Shot {
    static var page = PanelView.Page.overview
    static var days = 7
    static var picked: Date? = nil
    static var tab = SettingsTab.menuBar
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1])
let now = Date()
let cal = Calendar.current

func row(_ title: String, _ percent: Double, resetIn: TimeInterval, window: Double) -> LimitRow {
    LimitRow(title: title, percent: percent, resetsAt: now.addingTimeInterval(resetIn), windowSeconds: window)
}
let h: TimeInterval = 3600, d: TimeInterval = 86_400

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
        store.menuBarWindow = .short

        // Claude: 5-hour session 2h 51m in, running hot; weekly on pace.
        var c = AccountState()
        c.usage = UsageSnapshot(short: row("5-hour session", 72, resetIn: 2 * h + 9 * 60, window: 5 * h),
                                long: row("Weekly (all models)", 38, resetIn: 3 * d + 6 * h, window: 7 * d),
                                extras: [row("Weekly Sonnet", 21, resetIn: 3 * d + 6 * h, window: 7 * d)])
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
                                                                       row("Weekly limit", 12, resetIn: 4 * d + 2 * h, window: 7 * d)])]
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
        store.historySamples = samples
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

    func panel(_ name: String, selected: Int = 0, page: PanelView.Page = .overview, tab: SettingsTab = .menuBar,
               days: Int = 7, picked: Date? = nil) {
        Shot.page = page; Shot.tab = tab; Shot.days = days; Shot.picked = picked
        capture(name, PanelChrome { PanelView(store: makeStore(selected: selected)) })
    }

    func run() {
        // Menu bar item: the rings plus the optional text, on a dark menu bar strip.
        let store = makeStore(selected: 0)
        capture("menubar", HStack(spacing: 14) {
            Image(systemName: "wifi"); Image(systemName: "battery.75percent")
            HStack(spacing: 4) {
                Image(nsImage: store.ringImage)
                Text([store.sessionPercent, store.resetCountdown].compactMap { $0 }.joined(separator: " · "))
            }
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.18)))
            Text(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
        }
        .font(.system(size: 13)).foregroundStyle(.white)
        .padding(.horizontal, 14).padding(.vertical, 5)
        .background(Color(white: 0.12)))

        let empty = UsageStore()
        empty.accounts = []
        capture("welcome", PanelChrome { PanelView(store: empty) })

        panel("overview-claude")
        panel("overview-gemini", selected: 2)
        let picked = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))
        panel("history-7d", page: .history, picked: picked)
        panel("history-30d", page: .history, days: 30)
        panel("settings-rings", page: .settings, tab: .rings)
        panel("settings-alerts", page: .settings, tab: .alerts)
        panel("settings-menubar", page: .settings, tab: .menuBar)
        panel("settings-accounts", page: .settings, tab: .accounts)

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
