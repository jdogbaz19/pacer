import AppKit
import SwiftUI

/// How Pacer looks in the menu bar.
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case rings, paceBar, sparkline, paceDelta, ticker
    var id: String { rawValue }

    var label: String {
        switch self {
        case .rings: "Rings"
        case .paceBar: "Pace bar"
        case .sparkline: "Sparkline"
        case .paceDelta: "Pace delta"
        case .ticker: "Ticker"
        }
    }

    /// Whether the "Show usage %" and "Show reset time" options apply. Pace delta and Ticker draw their own text.
    var usesTextOptions: Bool { self != .paceDelta && self != .ticker }

    var blurb: String {
        switch self {
        case .rings: "Two rings: 5-hour outside, weekly inside"
        case .paceBar: "A bar with a tick at an even pace"
        case .sparkline: "The last 12 hours as a tiny line"
        case .paceDelta: "How far ahead or under pace you are"
        case .ticker: "Every account at a glance"
        }
    }
}

// MARK: Data

/// Everything the non-ring styles draw, gathered from the store (or sample values for the settings previews).
struct MenuBarReadout {
    struct Entry { var name: String; var percent: Double; var base: NSColor }

    var percent: Double?
    var expected: Double?
    var projectedHit: Date?
    var runsOut = false
    var resetsAt: Date?
    var history: [Double] = []
    var entries: [Entry] = []
    var palette = RingPalette()
    var alert = false
    var now = Date()
}

extension UsageStore {
    /// `sample` fills in made-up values for anything the store has no data for yet, so previews are never blank.
    func menuBarReadout(sample: Bool = false) -> MenuBarReadout {
        var out = MenuBarReadout()
        out.now = now
        out.alert = pulseNearLimit && accounts.contains(where: isNearLimit)
        if let account = displayedAccount { out.palette = palette(for: account.provider) }

        if let usage = displayedUsage {
            let row = usage.primary
            let isLong = usage.short == nil && usage.long != nil
            out.percent = row?.percent
            out.resetsAt = row?.resetsAt
            let pace = row.flatMap { row in
                displayedAccount.map { PaceResult.evaluate(row, now: now, history: historySamples, account: $0.id, long: isLong) }
                    ?? PaceResult.evaluate(row, now: now)
            }
            if let pace {
                out.expected = pace.expectedPercent
                out.projectedHit = pace.projectedHit
                out.runsOut = pace.runsOutBeforeReset
            }
            if let account = displayedAccount {
                let from = now.timeIntervalSince1970 - 12 * 3600
                out.history = historySamples
                    .filter { $0.account == account.id && $0.t >= from }
                    .compactMap { isLong ? $0.long : $0.short }
                if let current = row?.percent { out.history.append(current) }
            }
        }

        // The ticker follows the outer ring, like the other styles.
        let readable = accounts.compactMap { account -> (Account, Double)? in
            let s = state(account.id)
            guard !s.signedOut, let usage = s.usage else { return nil }
            guard let percent = usage.primary?.percent else { return nil }
            return (account, percent)
        }
        let names = Self.tickerNames(readable.map(\.0))
        out.entries = zip(readable, names).map { pair, name in
            MenuBarReadout.Entry(name: name, percent: pair.1, base: palette(for: pair.0.provider).outerColor)
        }

        if sample {
            if out.percent == nil {
                out.percent = 72
                out.expected = 57
                out.projectedHit = now.addingTimeInterval(67 * 60)
                out.runsOut = true
                out.resetsAt = now.addingTimeInterval(134 * 60)
            }
            if out.history.count < 2 { out.history = [4, 7, 9, 14, 18, 25, 31, 38, 46, 55, 63, 72] }
            if out.entries.isEmpty {
                out.entries = [.init(name: "Claude", percent: 72, base: Level.defaultBase),
                               .init(name: "GPT", percent: 91, base: Level.defaultBase),
                               .init(name: "Gem", percent: 14, base: Level.defaultBase)]
            }
        }
        return out
    }

    /// Short name for the ticker: "Claude", "GPT", "Gem", "GemChat", or the first 6 letters of a custom nickname.
    static func tickerName(_ account: Account) -> String {
        if account.name.trimmingCharacters(in: .whitespaces).isEmpty {
            switch account.provider {
            case .claude: return "Claude"
            case .chatgpt: return "GPT"
            case .gemini: return "Gem"
            case .geminiChat: return "GemChat"
            }
        }
        return String(account.label.prefix(6))
    }

    /// Ticker names for a list of accounts, numbered ("Claude 1", "Claude 2") when two would otherwise read the same.
    static func tickerNames(_ accounts: [Account]) -> [String] {
        let names = accounts.map(tickerName)
        var counts: [String: Int] = [:]
        for name in names { counts[name, default: 0] += 1 }
        var seen: [String: Int] = [:]
        return names.map { name in
            guard counts[name, default: 0] > 1 else { return name }
            seen[name, default: 0] += 1
            return "\(name) \(seen[name, default: 0])"
        }
    }
}

// MARK: Drawing

/// Menu bar images for the non-ring styles. Like `RingIcon`, they are not template images, and use translucent gray
/// tracks and mid-tone colors that read on both light and dark menu bars.
@MainActor
enum MenuBarArt {
    static let height: CGFloat = 18
    private static let barSize = NSSize(width: 38, height: 7)
    private static let dim = NSColor(white: 0.55, alpha: 1)
    private static let ahead = NSColor(srgbRed: 0.91, green: 0.54, blue: 0.16, alpha: 1)
    private static let under = NSColor(srgbRed: 0.25, green: 0.68, blue: 0.35, alpha: 1)

    private static func drawAlertDot(in rect: NSRect) {
        NSColor.systemRed.setFill()
        NSBezierPath(ovalIn: NSRect(x: rect.maxX - 6, y: rect.maxY - 6, width: 6, height: 6)).fill()
    }

    private static func make(width: CGFloat, alert: Bool, _ draw: @escaping (NSRect) -> Void) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            draw(rect)
            if alert { drawAlertDot(in: rect) }
            return true
        }
        image.isTemplate = false
        return image
    }

    // Pace bar

    static func paceBar(_ r: MenuBarReadout) -> NSImage {
        make(width: barSize.width + 3, alert: r.alert) { rect in
            let bar = NSRect(x: 0, y: rect.midY - barSize.height / 2, width: barSize.width, height: barSize.height)
            let track = NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2)
            NSColor.gray.withAlphaComponent(0.4).setFill()
            track.fill()
            if let percent = r.percent, percent > 0 {
                NSGraphicsContext.saveGraphicsState()
                track.addClip()
                let width = max(bar.width * CGFloat(min(percent, 100) / 100), bar.height)
                Level.color(for: percent, base: r.palette.outerColor).setFill()
                NSBezierPath(roundedRect: NSRect(x: bar.minX, y: bar.minY, width: width, height: bar.height),
                             xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            if let expected = r.expected {
                let x = bar.minX + bar.width * CGFloat(min(max(expected, 0), 100) / 100)
                let y0 = bar.minY - 2.5, y1 = bar.maxY + 2.5
                // Dark halo under a light core, so the tick shows on light and dark bars.
                for (width, color) in [(CGFloat(3), NSColor(white: 0, alpha: 0.55)), (1.3, NSColor(white: 1, alpha: 0.95))] {
                    let tick = NSBezierPath()
                    tick.move(to: NSPoint(x: x, y: y0))
                    tick.line(to: NSPoint(x: x, y: y1))
                    tick.lineWidth = width
                    tick.lineCapStyle = .round
                    color.setStroke()
                    tick.stroke()
                }
            }
        }
    }

    // Sparkline

    static func sparkline(_ r: MenuBarReadout) -> NSImage {
        make(width: 47, alert: r.alert) { rect in
            let plot = NSRect(x: 2.5, y: 3.5, width: 38, height: rect.height - 7)
            let base = NSBezierPath()
            base.move(to: NSPoint(x: plot.minX, y: plot.minY))
            base.line(to: NSPoint(x: plot.maxX, y: plot.minY))
            base.lineWidth = 1
            NSColor.gray.withAlphaComponent(0.4).setStroke()
            base.stroke()

            let current = r.percent ?? r.history.last
            let color = current.map { Level.color(for: $0, base: r.palette.outerColor) } ?? dim
            var values = r.history
            if values.count < 2 { values = [current ?? 0, current ?? 0] }
            let lo = values.min() ?? 0
            let hi = max(values.max() ?? 0, lo + 25)
            let points = values.enumerated().map { index, value in
                NSPoint(x: plot.minX + plot.width * CGFloat(index) / CGFloat(values.count - 1),
                        y: plot.minY + plot.height * CGFloat((value - lo) / (hi - lo)))
            }
            let line = NSBezierPath()
            line.move(to: points[0])
            for point in points.dropFirst() { line.line(to: point) }
            line.lineWidth = 1.75
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            color.setStroke()
            line.stroke()
            if let end = points.last {
                color.setFill()
                NSBezierPath(ovalIn: NSRect(x: end.x - 2.5, y: end.y - 2.5, width: 5, height: 5)).fill()
            }
        }
    }

    // Text styles

    private static var font: NSFont { NSFont.menuBarFont(ofSize: 0) }

    private static func textImage(_ segments: [(String, NSColor)], font: NSFont, alert: Bool) -> NSImage {
        let text = NSMutableAttributedString()
        for (string, color) in segments {
            text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]))
        }
        let size = text.size()
        let width = ceil(size.width) + (alert ? 7 : 1)
        return make(width: width, alert: alert) { rect in
            text.draw(at: NSPoint(x: 0, y: (rect.height - size.height) / 2))
        }
    }

    static func paceDelta(_ r: MenuBarReadout) -> NSImage {
        var segments: [(String, NSColor)] = []
        if let percent = r.percent, let expected = r.expected {
            let delta = Int((percent - expected).rounded())
            let tail: String
            if percent >= 100 {
                tail = "at limit"
            } else if r.runsOut, let hit = r.projectedHit {
                tail = hit > r.now ? "out in " + UsageStore.countdown(until: hit, from: r.now) : "at limit"
            } else {
                tail = "on pace"
            }
            if delta == 0 {
                segments = [("on pace", dim)]
            } else {
                let isAhead = delta > 0
                segments = [("\(isAhead ? "▲" : "▼") \(abs(delta))% \(isAhead ? "ahead" : "under")", isAhead ? ahead : under),
                            (" · \(tail)", dim)]
            }
        } else if let percent = r.percent {
            segments = [("\(Int(percent.rounded()))%", Level.color(for: percent.rounded(), base: r.palette.outerColor)),
                        (" · pace pending", dim)]
        } else {
            segments = [("Pacer", dim)]
        }
        return textImage(segments, font: font, alert: r.alert)
    }

    static func ticker(_ r: MenuBarReadout) -> NSImage {
        guard !r.entries.isEmpty else { return textImage([("No usage yet", dim)], font: font, alert: r.alert) }
        let numbers = NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .semibold)
        let text = NSMutableAttributedString()
        func add(_ string: String, _ font: NSFont, _ color: NSColor) {
            text.append(NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color]))
        }
        // Up to 3 accounts, then "+N", so a crowded menu bar stays narrow.
        for (index, entry) in r.entries.prefix(3).enumerated() {
            if index > 0 { add(" · ", font, dim) }
            add(entry.name + " ", font, dim)
            let shown = entry.percent.rounded()
            add("\(Int(shown))", numbers, Level.color(for: shown, base: entry.base))
        }
        if r.entries.count > 3 { add(" +\(r.entries.count - 3)", font, dim) }
        let size = text.size()
        return make(width: ceil(size.width) + (r.alert ? 7 : 1), alert: r.alert) { rect in
            text.draw(at: NSPoint(x: 0, y: (rect.height - size.height) / 2))
        }
    }
}

// MARK: Label

/// The menu bar label for one style. Rings is exactly the original label. `preview` is for the settings tiles,
/// which fill in sample values when nothing is loaded yet.
struct MenuBarStyleLabel: View {
    @ObservedObject var store: UsageStore
    var style: MenuBarStyle
    var preview = false

    var body: some View {
        switch style {
        case .rings:
            HStack(spacing: 4) {
                Image(nsImage: store.ringImage)
                let parts = [store.showsSessionPercent ? store.sessionPercent : nil,
                             store.showsCountdown ? store.resetCountdown : nil].compactMap { $0 }
                if !parts.isEmpty {
                    Text(parts.joined(separator: " · "))
                }
            }
        case .paceBar:
            graphic(MenuBarArt.paceBar)
        case .sparkline:
            graphic(MenuBarArt.sparkline)
        case .paceDelta:
            Image(nsImage: MenuBarArt.paceDelta(store.menuBarReadout(sample: preview)))
        case .ticker:
            Image(nsImage: MenuBarArt.ticker(store.menuBarReadout(sample: preview)))
        }
    }

    /// A drawn graphic followed by the usual text options (percent and reset time).
    private func graphic(_ draw: (MenuBarReadout) -> NSImage) -> some View {
        let readout = store.menuBarReadout(sample: preview)
        var parts: [String] = []
        if store.showsSessionPercent, let percent = readout.percent { parts.append("\(Int(percent.rounded()))%") }
        if store.showsCountdown, let reset = readout.resetsAt { parts.append(UsageStore.countdown(until: reset, from: readout.now)) }
        return HStack(spacing: 4) {
            Image(nsImage: draw(readout))
            if !parts.isEmpty { Text(parts.joined(separator: " · ")) }
        }
    }
}

// MARK: Settings picker

/// A 2-column grid of preview tiles, one per style. The selected tile has an accent border.
struct MenuBarStylePicker: View {
    @ObservedObject var store: UsageStore

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(MenuBarStyle.allCases) { style in
                tile(style)
            }
        }
    }

    private func tile(_ style: MenuBarStyle) -> some View {
        let selected = store.menuBarStyle == style
        return Button {
            store.menuBarStyle = style
        } label: {
            VStack(spacing: 6) {
                FitWidth { MenuBarStyleLabel(store: store, style: style, preview: true) }
                    .frame(height: 24)
                Text(style.label)
                    .font(.caption)
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(style.blurb)
        .accessibilityLabel("\(style.label), \(style.blurb)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Shows its content at natural size, shrinking it to fit when the space is narrower.
private struct FitWidth<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var natural = CGSize(width: 1, height: 1)

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1, proxy.size.width / max(natural.width, 1))
            content
                .fixedSize()
                .background(GeometryReader { inner in
                    Color.clear.onAppear { natural = inner.size }
                        .onChange(of: inner.size) { _, size in natural = size }
                })
                .scaleEffect(scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
