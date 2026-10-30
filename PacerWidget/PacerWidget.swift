import SwiftUI
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPayload?
}

struct UsageTimelineProvider: TimelineProvider {
    private static let sample = WidgetPayload(accounts: [
        WidgetAccount(id: UUID(), label: "Claude",
                      short: WidgetLimit(title: "5-hour session", percent: 42, resetsAt: .now.addingTimeInterval(8040)),
                      long: WidgetLimit(title: "Weekly", percent: 17, resetsAt: .now.addingTimeInterval(4 * 86_400)),
                      signedOut: false)
    ], updated: .now)

    func placeholder(in context: Context) -> UsageEntry { UsageEntry(date: .now, payload: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(UsageEntry(date: .now, payload: context.isPreview ? Self.sample : WidgetShare.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let entry = UsageEntry(date: .now, payload: WidgetShare.read())
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(15 * 60))))
    }
}

private func resetText(_ limit: WidgetLimit?) -> Text? {
    guard let reset = limit?.resetsAt, reset > .now else { return nil }
    return Text(reset, style: .relative)
}

private func percentText(_ value: Double) -> String { "\(Int(value.rounded()))%" }

struct BarRow: View {
    let title: String
    let limit: WidgetLimit?
    var base = Level.defaultBase

    var body: some View {
        if let limit {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer()
                    Text(percentText(limit.percent)).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.12))
                        Capsule().fill(levelColor(limit.percent, base: base)).frame(width: geo.size.width * min(limit.percent, 100) / 100)
                    }
                }
                .frame(height: 6)
            }
        }
    }
}

struct SmallView: View {
    let account: WidgetAccount?

    var body: some View {
        if let account, !account.signedOut, account.short != nil || account.long != nil {
            VStack(spacing: 6) {
                RingsView(outer: account.short?.percent, inner: account.long?.percent, palette: account.palette ?? RingPalette()).frame(width: 84, height: 84)
                if let text = resetText(account.short ?? account.long) {
                    text.font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                Text(account.label).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
        } else {
            Text(account?.signedOut == true ? "Sign in to Pacer" : "Open Pacer to start")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
}

struct UsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        let accounts = entry.payload?.accounts ?? []
        switch family {
        case .systemSmall:
            SmallView(account: accounts.first { $0.short != nil || $0.long != nil } ?? accounts.first)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 10) {
                ForEach(accounts.prefix(3)) { account in
                    if account.signedOut { Text("\(account.label): signed out").font(.system(size: 12)).foregroundStyle(.secondary) }
                    else { BarRow(title: account.label, limit: account.short ?? account.long,
                                    base: (account.short == nil ? account.palette?.innerColor : account.palette?.outerColor) ?? Level.defaultBase) }
                }
                if accounts.isEmpty { Text("Open Pacer to start").font(.system(size: 12)).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(accounts.prefix(4)) { account in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(account.label).font(.system(size: 13, weight: .medium))
                        if account.signedOut { Text("Signed out").font(.system(size: 12)).foregroundStyle(.secondary) }
                        BarRow(title: account.short?.title ?? "", limit: account.short, base: account.palette?.outerColor ?? Level.defaultBase)
                        BarRow(title: account.long?.title ?? "", limit: account.long, base: account.palette?.innerColor ?? Level.defaultBase)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct PacerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShare.kind, provider: UsageTimelineProvider()) { entry in
            UsageWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Pacer")
        .description("Your AI usage limits at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct PacerWidgetBundle: WidgetBundle {
    var body: some Widget { PacerWidget() }
}
