import SwiftUI

/// Streaks screen: weekly-limit streak, the last 10 weeks, this week's goals and a "use it or lose it" nudge.
struct StreaksView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject private var streaks = StreakStore.shared
    /// Bumped when a snooze is saved, so the nudge hides straight away.
    @State private var snoozeVersion = 0

    var body: some View {
        if let account = store.selected {
            content(account)
        }
    }

    private func content(_ account: Account) -> some View {
        let now = store.now
        let summary = streaks.summary(for: account.id, now: now)
        let usage = store.state(account.id).usage
        let nudge = usage.flatMap { Streaks.nudge(rows: $0.rows, now: now) }
        return VStack(alignment: .leading, spacing: 12) {
            if summary.hasCompletedWeek {
                header(summary)
                weekStrip(summary)
            } else {
                Text("Your streak starts after your first full week.")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 64)
            }
            if let usage {
                goals(account: account, usage: usage, summary: summary, now: now)
            }
            if let nudge, !isSnoozed(account, now: now) {
                nudgeCard(nudge, account: account, now: now)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Streak

    private func header(_ summary: StreakSummary) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text("\(summary.currentStreak)").font(.system(size: 34, weight: .bold)).monospacedDigit()
            VStack(alignment: .leading, spacing: 2) {
                Text("week streak").font(.system(size: 13, weight: .semibold))
                Text(subline(summary)).font(.system(size: 11)).foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func subline(_ summary: StreakSummary) -> String {
        if summary.hitThisWeek {
            let ended = summary.count > 0 ? "It ended a \(summary.count)-week streak. " : ""
            return "Weekly limit hit this week. " + ended + "A new streak can start next week."
        }
        if let since = summary.since {
            return "No weekly limit hit since " + since.formatted(.dateTime.month(.abbreviated).day())
        }
        return summary.lastWeek == .hit ? "Last week hit the weekly limit." : "Keep this week clean to start a streak."
    }

    private func weekStrip(_ summary: StreakSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                ForEach(summary.recent) { cell in
                    RoundedRectangle(cornerRadius: 3).fill(color(cell.outcome))
                        .frame(height: 20)
                        .help(help(cell))
                }
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Color.muted, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .frame(height: 20)
                    .help("This week")
            }
            HStack(spacing: 10) {
                legend("Clean", color(.clean))
                legend("Close call", color(.near))
                legend("Hit limit", color(.hit))
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(Color.muted, style: StrokeStyle(lineWidth: 1, dash: [2, 1.5]))
                        .frame(width: 9, height: 9)
                    Text("This week")
                }
            }
            .font(.system(size: 10)).foregroundStyle(Color.muted)
        }
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(title)
        }
    }

    private func color(_ outcome: WeekOutcome?) -> Color {
        switch outcome {
        case .clean: levelColor(0)
        case .near: levelColor(70)
        case .hit: levelColor(100)
        case nil: Color.primary.opacity(0.10)
        }
    }

    private func help(_ cell: WeekCell) -> String {
        let week = "Week of " + cell.start.formatted(.dateTime.month(.abbreviated).day())
        switch cell.outcome {
        case .clean: return week + ": clean"
        case .near: return week + ": close call"
        case .hit: return week + ": hit the limit"
        case nil: return week + ": no data"
        }
    }

    // MARK: Goals

    private func goals(account: Account, usage: UsageSnapshot, summary: StreakSummary, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This week's goals").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.muted)
            if let long = usage.long {
                let peak = max(long.percent, summary.currentLongPeak ?? 0)
                let hit = peak >= 99
                card {
                    HStack {
                        Text("Stay under the weekly limit").font(.system(size: 12))
                        Spacer(minLength: 8)
                        Text(hit ? "Hit" : "\(Int(long.percent.rounded()))%")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(hit ? levelColor(100) : (peak >= 85 ? Color.warnText : levelColor(0)))
                    }
                }
            }
            if let short = usage.short {
                shortGoal(account: account, short: short, summary: summary, now: now)
            }
            if let long = usage.long {
                card {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Use at least 50% of the week").font(.system(size: 12))
                            Spacer(minLength: 8)
                            HStack(spacing: 3) {
                                if long.percent >= 50 { Image(systemName: "checkmark") }
                                Text("\(Int(long.percent.rounded()))%")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(long.percent >= 50 ? levelColor(0) : Color.primary)
                        }
                        progressBar(long.percent)
                    }
                }
            }
        }
    }

    private func shortGoal(account: Account, short: LimitRow, summary: StreakSummary, now: Date) -> some View {
        // A reset time that has passed means the limit started over, so only this week's recorded peak counts.
        let hitThisWeek = max(short.effectivePercent(now: now), summary.currentShortPeak ?? 0) >= 99
        let pace = short.hasReset(now: now) ? nil : PaceResult.evaluate(
            short, now: now, history: store.historySamples, account: account.id, long: false)
        let atRisk = !hitThisWeek && (pace?.runsOutBeforeReset ?? false)
        return card {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Never hit the 5-hour limit").font(.system(size: 12))
                    Spacer(minLength: 8)
                    Text(hitThisWeek ? "Hit" : (atRisk ? "At risk" : "OK"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(hitThisWeek ? levelColor(100) : (atRisk ? Color.warnText : levelColor(0)))
                }
                if atRisk, let hit = pace?.projectedHit {
                    Text(runOutText(account: account, hit: hit, reset: pace?.resetsAt, now: now))
                        .font(.system(size: 11)).foregroundStyle(Color.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func runOutText(account: Account, hit: Date, reset: Date?, now: Date) -> String {
        var text = "At this pace \(account.label)'s 5-hour limit runs out \(Urgency.when(until: hit, from: now, about: true))"
        if let reset, reset.timeIntervalSince(hit) >= 60 { text += ", before it resets \(Urgency.clock(reset, now: now))" }
        return text + "."
    }

    private func progressBar(_ percent: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                Capsule().fill(Color.accentColor)
                    .frame(width: geo.size.width * min(max(percent, 0), 100) / 100)
                Rectangle().fill(Color.primary.opacity(0.7))
                    .frame(width: 1.5, height: 10)
                    .offset(x: geo.size.width * 0.5 - 0.75)
            }
        }
        .frame(height: 6)
        .accessibilityLabel("\(Int(percent.rounded())) percent of the week used, goal 50 percent")
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }

    // MARK: Use it or lose it

    private func nudgeCard(_ nudge: UseItNudge, account: Account, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Use it or lose it").font(.system(size: 12, weight: .semibold))
            Text("\(nudge.title) is at \(Int(nudge.percent.rounded()))% and resets \(Urgency.when(until: nudge.resetsAt, from: now)). About \(Int(nudge.unusedPercent.rounded()))% will go unused.")
                .font(.system(size: 11)).foregroundStyle(Color.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button("Snooze until tomorrow") {
                UserDefaults.standard.set(Streaks.tomorrow(from: now).timeIntervalSince1970, forKey: Self.snoozeKey(account))
                snoozeVersion += 1
            }
            .font(.system(size: 11))
            .padding(.top, 2)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.14)))
    }

    static func snoozeKey(_ account: Account) -> String { "pacer.streakNudgeSnoozedUntil.\(account.id.uuidString)" }

    private func isSnoozed(_ account: Account, now: Date) -> Bool {
        _ = snoozeVersion
        let until = UserDefaults.standard.double(forKey: Self.snoozeKey(account))
        return until > now.timeIntervalSince1970
    }
}
