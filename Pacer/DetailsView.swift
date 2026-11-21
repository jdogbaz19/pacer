import Charts
import SwiftUI

/// The top bar of every screen that sits one level below the main one: a back button, a title and an optional
/// control on the right.
struct PanelHeader<Trailing: View>: View {
    var back: String
    var title: String
    var onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                // Room for "‹ Overview" on the left and the same on the right, so long nicknames truncate instead of
                // running under the back button. (The panel is 320 pt wide.)
                .padding(.horizontal, 92)
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text(back).lineLimit(1)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Color.accentColor)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: 110, alignment: .leading)
                .accessibilityLabel("Back to \(back)")
                Spacer(minLength: 0)
                trailing
            }
        }
    }
}

extension PanelHeader where Trailing == EmptyView {
    init(back: String, title: String, onBack: @escaping () -> Void) {
        self.init(back: back, title: title, onBack: onBack) { EmptyView() }
    }
}

/// One account's History, Plan and Streaks behind a single switch, reached from the main screen.
struct DetailsView: View {
    @ObservedObject var store: UsageStore
    var back: () -> Void
    @State private var section = DetailSection.history

    enum DetailSection: String, CaseIterable, Identifiable {
        case history = "History", plan = "Plan", streaks = "Streaks"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 10) {
            PanelHeader(back: "Overview", title: store.selected?.label ?? "Details", onBack: back) {
                if store.accounts.count > 1 { accountMenu }
            }
            SlidingSegmented(items: DetailSection.allCases, selection: $section, label: \.rawValue)
            SmoothSwap(key: section) {
                switch section {
                case .history: HistoryPage(store: store)
                case .plan: PlanView(store: store)
                case .streaks: StreaksView(store: store)
                }
            }
            .frame(minHeight: 330, alignment: .top)
        }
    }

    /// Look at another account's history without going back.
    private var accountMenu: some View {
        Menu {
            ForEach(store.accounts) { account in
                Button {
                    store.selectedID = account.id
                } label: {
                    if account.id == store.selectedID {
                        Label(account.label, systemImage: "checkmark")
                    } else {
                        Text(account.label)
                    }
                }
            }
        } label: {
            Image(systemName: "person.2").font(.system(size: 12))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Show another account")
        .accessibilityLabel("Show another account")
    }
}

struct HistoryPage: View {
    @ObservedObject var store: UsageStore
    @State private var days = 7
    @State private var picked: Date?

    var body: some View {
        let peaks = HistoryStore.dailyPeaks(store.historySamples, account: store.selected?.id ?? UUID(), days: days, now: store.now)
        let summary = HistoryStore.summary(peaks)
        // With 5-hour readings the bars are total use (100 is one full window); without, each day's peak.
        let totals = peaks.contains { $0.used != nil }
        let values = peaks.compactMap { totals ? $0.used : $0.peak }
        let average = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        let top = max(100, ((values.max() ?? 0) / 100).rounded(.up) * 100)
        let ticks: [Double] = top <= 100 ? [0, 50, 100] : Array(stride(from: 0, through: top, by: top > 500 ? 200 : 100))
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(totals ? "Last \(days) days, used" : "Last \(days) days, peak").font(.system(size: 14, weight: .medium))
                Spacer()
                SlidingSegmented(items: [7, 30], selection: $days, label: { "\($0)d" }).frame(width: 92)
            }
            if peaks.allSatisfy({ $0.peak == nil }) {
                Text("History starts building now. Check back after a day of use.")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(peaks) { day in
                        if let value = totals ? day.used : day.peak {
                            BarMark(x: .value("Day", day.date, unit: .day), y: .value(totals ? "Used" : "Peak", value))
                                .foregroundStyle(levelColor(value))
                                .cornerRadius(days == 7 ? 3 : 1.5)
                                .opacity(picked == nil || picked == day.date ? 1 : 0.4)
                        }
                    }
                    // A line at every full window: 100 is the limit, 200 is two windows' worth, and so on.
                    ForEach(Set(ticks.filter { $0 >= 100 } + [100]).sorted(), id: \.self) { line in
                        RuleMark(y: .value("Limit", line)).foregroundStyle(.secondary.opacity(0.4)).lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3]))
                    }
                    if let average {
                        RuleMark(y: .value("Average", average))
                            .foregroundStyle(Color.primary.opacity(0.7))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 3]))
                            // Kept inside the plot, so a high average doesn't need extra room above the 100 line.
                            .annotation(position: .top, alignment: .trailing, spacing: 2,
                                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                Text("avg \(Int(average.rounded()))%").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary)
                                    .padding(.horizontal, 3)
                                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(nsColor: .windowBackgroundColor).opacity(0.85)))
                            }
                    }
                }
                .chartYScale(domain: 0...top)
                .chartYAxis {
                    AxisMarks(values: ticks) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel { if let v = value.as(Double.self) { Text("\(Int(v))%") } }
                    }
                }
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
                    if totals {
                        statTile("Limit reached", summary.windowsMaxed == 1 ? "1 time" : "\(summary.windowsMaxed) times")
                    } else {
                        statTile("Hit limit", summary.hitLimitDays == 1 ? "1 day" : "\(summary.hitLimitDays) days")
                    }
                    statTile("Busiest day", summary.busiestDay.map { $0.formatted(days == 7 ? .dateTime.weekday(.wide) : .dateTime.month(.abbreviated).day()) } ?? "None")
                }
                if let day = peaks.first(where: { $0.date == picked }), let peak = day.peak {
                    let rounded = Int(peak.rounded())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.system(size: 11)).foregroundStyle(Color.muted)
                        if let used = day.used {
                            HStack(spacing: 6) {
                                Text("Used \(Int(used.rounded()))%").font(.system(size: 15, weight: .medium))
                                Text(day.windowsMaxed == 0 ? "· limit not reached"
                                     : "· limit reached \(day.windowsMaxed == 1 ? "once" : "\(day.windowsMaxed) times")")
                                    .foregroundStyle(Color.muted)
                            }
                            Text(detailLine(peak: rounded, weekly: day.weeklyUsed))
                                .font(.system(size: 11)).foregroundStyle(Color.muted)
                        } else {
                            HStack(spacing: 6) {
                                Text("Peak \(rounded)%").font(.system(size: 15, weight: .medium))
                                Text(peak >= 99 ? "· hit your limit" : "· \(100 - rounded)% to spare").foregroundStyle(Color.muted)
                            }
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.08)))
                } else {
                    Text(totals ? "Each bar adds up that day's 5-hour use, so 100% is one full window. Click a bar for its detail."
                                : "Click a bar for that day's detail.")
                        .font(.system(size: 11)).foregroundStyle(Color.muted).frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: days) { picked = nil }
        .onChange(of: store.selectedID) { picked = nil }
    }

    private func detailLine(peak: Int, weekly: Double?) -> String {
        var text = "Highest reading \(peak)%"
        if let weekly, weekly.rounded() >= 1 { text += " · weekly limit +\(Int(weekly.rounded()))%" }
        return text
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Color.muted)
            Text(value).font(.system(size: 15, weight: .medium))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }
}
