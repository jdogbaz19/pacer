import Foundation

/// How fast a limit is being used compared with an even pace across its window.
struct PaceResult {
    let expectedPercent: Double
    let projectedHit: Date?
    let resetsAt: Date
    let runsOutBeforeReset: Bool

    /// Minutes between running out and the reset, when you'd run out first.
    func minutesEarly(now: Date) -> Int? {
        guard runsOutBeforeReset, let hit = projectedHit else { return nil }
        return max(1, Int((resetsAt.timeIntervalSince(hit) / 60).rounded()))
    }

    static func evaluate(_ row: LimitRow, now: Date) -> PaceResult? {
        guard let window = row.windowSeconds, window > 0, let reset = row.resetsAt else { return nil }
        let elapsed = window - reset.timeIntervalSince(now)
        // Too early in the window, or not started, gives noisy projections.
        guard elapsed >= 600, elapsed < window else { return nil }
        let expected = elapsed / window * 100
        var hit: Date?
        if row.percent >= 5, row.percent < 100 {
            let ratePerSecond = row.percent / elapsed
            hit = now.addingTimeInterval((100 - row.percent) / ratePerSecond)
        } else if row.percent >= 100 {
            hit = now
        }
        return PaceResult(expectedPercent: expected, projectedHit: hit, resetsAt: reset,
                          runsOutBeforeReset: hit.map { $0 < reset } ?? false)
    }
}
