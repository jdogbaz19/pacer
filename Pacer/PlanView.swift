import SwiftUI

extension ResetPlanner {
    /// Plans from the store's signed-in accounts that have usage.
    @MainActor
    init(store: UsageStore) {
        let inputs = store.accounts.compactMap { account -> Input? in
            let state = store.state(account.id)
            guard !state.signedOut, let usage = state.usage else { return nil }
            return Input(id: account.id, label: account.label, provider: account.provider, usage: usage)
        }
        self.init(inputs: inputs, now: store.now, history: store.historySamples)
    }
}

/// The Plan screen: a 24 hour timeline with one lane per account, the best time for a big task, and lockout warnings.
struct PlanView: View {
    @ObservedObject var store: UsageStore

    private let labelWidth: CGFloat = 76
    private let laneHeight: CGFloat = 16

    private var inUseColor: Color { levelColor(70) }
    private var lockedColor: Color { levelColor(95) }
    private var freshColor: Color { levelColor(0).opacity(0.6) }

    var body: some View {
        let plan = ResetPlanner(store: store)
        if plan.isEmpty {
            VStack(spacing: 6) {
                Text("Nothing to plan yet").font(.system(size: 13, weight: .medium))
                Text("Reset times appear here once an account has usage to show.")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 150)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                timeline(plan)
                bestCard(plan)
                headsUpCard(plan)
            }
        }
    }

    // MARK: Timeline

    private func timeline(_ plan: ResetPlanner) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Next 24 hours, all accounts").font(.system(size: 11)).foregroundStyle(Color.muted)
            VStack(spacing: 6) {
                ForEach(plan.lanes) { lane in
                    HStack(spacing: 8) {
                        Text(lane.label).font(.system(size: 11)).foregroundStyle(Color.muted).lineLimit(1)
                            .frame(width: labelWidth, alignment: .leading)
                        track(lane, plan: plan)
                    }
                }
            }
            HStack(spacing: 0) {
                Color.clear.frame(width: labelWidth + 8, height: 1)
                ForEach(Array(["now", "+6h", "+12h", "+18h", "+24h"].enumerated()), id: \.offset) { index, text in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(text)
                }
            }
            .font(.system(size: 10)).foregroundStyle(Color.muted)
            legend(showBest: plan.bestWindow != nil)
        }
    }

    private func track(_ lane: ResetPlanner.Lane, plan: ResetPlanner) -> some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.06))
                ZStack(alignment: .topLeading) {
                    ForEach(Array(lane.segments.enumerated()), id: \.offset) { _, segment in
                        let from = plan.fraction(of: segment.start), to = plan.fraction(of: segment.end)
                        Rectangle().fill(color(segment.kind))
                            .frame(width: max(0, (to - from) * width), height: laneHeight)
                            .offset(x: from * width)
                    }
                }
                // Offsets don't affect layout, so without this the clip stops at the widest segment, short of the lane's end.
                .frame(width: width, height: laneHeight, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                if let best = plan.bestWindow, best.laneID == lane.id {
                    let from = plan.fraction(of: best.start), to = plan.fraction(of: best.end)
                    RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary, lineWidth: 1.5))
                        .frame(width: max(6, (to - from) * width), height: laneHeight)
                        .offset(x: min(from * width, max(0, width - 6)))
                }
            }
        }
        .frame(height: laneHeight)
    }

    private func color(_ kind: ResetPlanner.SegmentKind) -> Color {
        switch kind {
        case .inUse: inUseColor
        case .lockedOut: lockedColor
        case .fresh: freshColor
        }
    }

    private func legend(showBest: Bool) -> some View {
        HStack(spacing: 8) {
            legendItem("In use", fill: inUseColor)
            legendItem("Locked out", fill: lockedColor)
            legendItem("Fresh", fill: freshColor)
            if showBest {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).strokeBorder(Color.primary, lineWidth: 1.5).frame(width: 9, height: 9)
                    Text("Best window")
                }
            }
        }
        .font(.system(size: 11)).foregroundStyle(Color.muted)
    }

    private func legendItem(_ title: String, fill: Color) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(fill).frame(width: 9, height: 9)
            Text(title)
        }
    }

    // MARK: Cards

    private func bestCard(_ plan: ResetPlanner) -> some View {
        var parts: [(String, Bool)] = []
        if let now = plan.workNow {
            parts += [("Work in ", false), (now.label, true), (" now, it has the most room left.", false)]
        } else {
            parts += [("Every account is locked out right now.", false)]
        }
        if let best = plan.bestWindow {
            let hours = Int((best.end.timeIntervalSince(best.start) / 3600).rounded())
            parts += [(" Start a long ", false), (best.label, true), (" task at ", false),
                      (clock(best.start, now: plan.now), true), (", right after it resets", false),
                      (hours >= 1 ? ", for about \(hours) hours of fresh quota." : ".", false)]
        } else if plan.workNow != nil {
            parts += [(" No account is close to its limit, so start anything now.", false)]
        }
        return card("Best time for a big task", body: rich(parts))
    }

    private func headsUpCard(_ plan: ResetPlanner) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Heads up").font(.system(size: 12, weight: .semibold))
            if plan.headsUp.isEmpty {
                Text("No lockouts expected in the next 24 hours at your current pace.")
                    .font(.system(size: 12)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(plan.headsUp) { item in
                    Text(headsUpText(item, now: plan.now))
                        .font(.system(size: 12)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }

    private func headsUpText(_ item: ResetPlanner.HeadsUp, now: Date) -> AttributedString {
        let back = clock(item.resumes, now: now)
        switch item.kind {
        case .lockedNow:
            let left = Urgency.when(until: item.resumes, from: now)
            return rich([(item.label, true), ("'s \(item.limitName) is used up until ", false), (back, true),
                         (" (back \(left)).", false)])
        case .projected:
            let gap = Urgency.span(until: item.resumes, from: item.start)
            let before = gap == "now" ? "" : ", about \(gap) before it"
            return rich([(item.label, true), ("'s \(item.limitName) is on pace to run out at ", false),
                         (clock(item.start, now: now), true),
                         (gap == "now" ? ", just before it resets at \(back)." : "\(before) resets at \(back).", false)])
        }
    }

    private func card(_ title: String, body: AttributedString) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(body).font(.system(size: 12)).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
    }

    // MARK: Formatting

    /// Joins text pieces, bolding the ones marked true.
    private func rich(_ parts: [(String, Bool)]) -> AttributedString {
        var result = AttributedString()
        for (text, bold) in parts {
            var piece = AttributedString(text)
            if bold { piece.font = .system(size: 12, weight: .semibold); piece.foregroundColor = .primary }
            result += piece
        }
        return result
    }

    /// A clock time, with "tomorrow" or the weekday when it is not today.
    private func clock(_ date: Date, now: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow \(time)"
        }
        return "\(date.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }
}
