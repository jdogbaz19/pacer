import Foundation

/// One reading of a limit's percent at a moment, used to measure how fast usage is moving right now.
struct RateSample: Equatable {
    let t: Date
    let percent: Double
}

extension LimitRow {
    /// True once the reset time has passed. The limit has started over, but the next check hasn't reported it yet.
    func hasReset(now: Date) -> Bool {
        guard let resetsAt else { return false }
        return resetsAt <= now
    }

    /// The percent to treat as current: 0 once the reset time has passed (until the next check says otherwise).
    func effectivePercent(now: Date) -> Double { hasReset(now: now) ? 0 : percent }
}

/// How fast a limit is being used compared with an even pace across its window.
struct PaceResult {
    let expectedPercent: Double
    let projectedHit: Date?
    let resetsAt: Date
    let runsOutBeforeReset: Bool
    /// Percent of the limit used per second, as measured recently (or across the window when there is no recent data).
    /// Zero when usage hasn't moved. Nil when the limit is already full.
    let ratePerSecond: Double?

    /// Too early in a window gives noisy projections: 10 minutes for the 5-hour limit, 6 hours for a weekly one.
    static func minimumElapsed(window: TimeInterval) -> TimeInterval { window > 86_400 ? 6 * 3600 : 600 }
    /// How far back the recent rate looks: 45 minutes for the 5-hour limit, 6 hours for a weekly one.
    static func lookback(window: TimeInterval) -> TimeInterval { window > 86_400 ? 6 * 3600 : 45 * 60 }

    /// `recent` is this limit's earlier readings (see `samples(from:account:long:)`). With enough of them, the forecast
    /// uses the rate over the last while instead of the average since the window started, so a burst followed by a
    /// break stops looking like a crisis, and no recent movement means no "runs out" warning.
    static func evaluate(_ row: LimitRow, now: Date, recent: [RateSample] = []) -> PaceResult? {
        guard let window = row.windowSeconds, window > 0, let reset = row.resetsAt else { return nil }
        let elapsed = window - reset.timeIntervalSince(now)
        guard elapsed >= minimumElapsed(window: window), elapsed < window else { return nil }
        let expected = elapsed / window * 100
        var hit: Date?
        var rate: Double?
        if row.percent >= 100 {
            hit = now
        } else if row.percent > 0 {
            let measured = recentRate(row, now: now, elapsed: elapsed, window: window, recent: recent) ?? row.percent / elapsed
            rate = measured
            if measured > 0 { hit = now.addingTimeInterval((100 - row.percent) / measured) }
        } else {
            rate = 0
        }
        return PaceResult(expectedPercent: expected, projectedHit: hit, resetsAt: reset,
                          runsOutBeforeReset: hit.map { $0 < reset } ?? false, ratePerSecond: rate)
    }

    /// Percent per second over the lookback, or nil when there isn't enough recent data to say. It is the slower of the
    /// full lookback and its second half, so a burst followed by a pause stops counting once the pause is long enough.
    private static func recentRate(_ row: LimitRow, now: Date, elapsed: TimeInterval, window: TimeInterval,
                                   recent: [RateSample]) -> Double? {
        let look = lookback(window: window)
        guard let full = rate(row, now: now, elapsed: elapsed, look: look, recent: recent) else { return nil }
        // Usage moves in whole percents, so a slow but steady burn can show no change in the shorter half. Only a
        // flat full lookback means usage has stopped.
        guard full > 0, let half = rate(row, now: now, elapsed: elapsed, look: look / 2, recent: recent), half > 0 else { return full }
        return min(full, half)
    }

    private static func rate(_ row: LimitRow, now: Date, elapsed: TimeInterval, look: TimeInterval,
                             recent: [RateSample]) -> Double? {
        let from = max(now.addingTimeInterval(-look), now.addingTimeInterval(-elapsed))
        var points = recent.filter { $0.t >= from && $0.t < now }.sorted { $0.t < $1.t }
        points.append(RateSample(t: now, percent: row.percent))
        // Usage only goes up within a window, so a drop means an earlier window; start after it.
        var start = 0
        for index in 1..<points.count where points[index].percent < points[index - 1].percent - 0.01 { start = index }
        let anchor = points[start]
        let span = now.timeIntervalSince(anchor.t)
        guard span >= look / 4 else { return nil }
        return max(0, row.percent - anchor.percent) / span
    }

    /// The history readings for one account's short or long limit from the last 7 hours (all `evaluate` can use).
    /// History is in time order, so this walks back from the newest and stops early.
    static func samples(from history: [HistorySample], account: UUID, long: Bool, now: Date) -> [RateSample] {
        let cutoff = now.timeIntervalSince1970 - 7 * 3600
        var out: [RateSample] = []
        for sample in history.reversed() {
            if sample.t < cutoff { break }
            guard sample.account == account, let percent = long ? sample.long : sample.short else { continue }
            out.append(RateSample(t: Date(timeIntervalSince1970: sample.t), percent: percent))
        }
        return out.reversed()
    }

    /// Convenience for callers that have the store's history: pass the account and whether `row` is its long limit.
    /// History holds the 5-hour and weekly limits, so a Claude row the rings moved (or a per-model limit like Fable)
    /// uses its own history column, or none.
    static func evaluate(_ row: LimitRow, now: Date, history: [HistorySample], account: UUID, long: Bool) -> PaceResult? {
        var long = long
        switch row.key {
        case nil: break
        case UsageSnapshot.claudeShortKey: long = false
        case UsageSnapshot.claudeLongKey: long = true
        default: return evaluate(row, now: now)
        }
        return evaluate(row, now: now, recent: samples(from: history, account: account, long: long, now: now))
    }
}
