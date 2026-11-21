import Foundation

struct HistorySample: Codable, Equatable {
    var t: TimeInterval
    var account: UUID
    var short: Double?
    var long: Double?

    /// The value charted per day: the short window when there is one, else the long window.
    var primary: Double? { short ?? long }
}

struct DayPeak: Identifiable {
    let date: Date
    let peak: Double?
    /// Total used that day: every rise in the 5-hour reading added up, so 100 is one full window's worth and a
    /// busy day goes well past it. Nil when the account has no 5-hour readings (the peak is charted instead).
    var used: Double? = nil
    /// How many times the 5-hour limit was reached that day.
    var windowsMaxed = 0
    /// Share of the weekly limit used that day (rises in the weekly reading added up). Nil without 5-hour readings.
    var weeklyUsed: Double? = nil
    var id: Date { date }
}

struct HistorySummary {
    /// Days whose peak reached the limit.
    let hitLimitDays: Int
    /// Times the 5-hour limit was reached across the range.
    let windowsMaxed: Int
    /// The day with the most use (by total used when there is one, else by peak).
    let busiestDay: Date?
}

enum HistoryStore {
    static let keepDays = 30

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pacer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [HistorySample] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([HistorySample].self, from: data)) ?? []
    }

    /// Writes happen one at a time on a background queue, so a big file never blocks the menu.
    private static let queue = DispatchQueue(label: "pacer.history", qos: .utility)

    static func save(_ samples: [HistorySample]) {
        queue.async {
            guard let data = try? JSONEncoder().encode(samples) else { return }
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// Waits for queued writes (used when the app quits).
    static func flush() { queue.sync {} }

    /// Queued behind any save already waiting, so a pending write can't bring the file back.
    static func erase() { queue.async { try? FileManager.default.removeItem(at: fileURL) } }

    /// Adds a sample (skipping near-duplicates within a minute) and drops anything older than 30 days, measured from
    /// now rather than from the newest sample, and anything dated in the future (a clock that was set ahead).
    static func appending(_ samples: [HistorySample], _ sample: HistorySample, now: Date = .now) -> [HistorySample] {
        let current = now.timeIntervalSince1970
        let cutoff = current - Double(keepDays) * 86_400
        let latest = current + 300
        guard sample.t <= latest else { return samples.filter { $0.t >= cutoff && $0.t <= latest } }
        var kept = samples.filter { $0.t >= cutoff && $0.t <= latest }
        if let last = kept.last(where: { $0.account == sample.account }),
           sample.t - last.t < 60, last.short == sample.short, last.long == sample.long { return kept }
        kept.append(sample)
        return kept
    }

    /// A drop of at least this many points in a reading means the limit reset (smaller dips are rounding noise).
    static let resetDrop = 5.0

    /// What one reading (the 5-hour or the weekly percentage) did on each day.
    struct Activity {
        /// Every rise added up. When the reading drops back (a reset), what it dropped to counts as used since.
        var used: [Date: Double] = [:]
        /// Times the reading reached 99% or more after being below it.
        var maxed: [Date: Int] = [:]
    }

    /// Walks one account's readings in time order. Each rise is credited to the day of the later sample, so use
    /// across midnight, or after a gap with Pacer closed, lands on the day it was seen. Use while Pacer wasn't
    /// running can't be seen, so totals can only run low.
    static func activity(_ points: [(t: TimeInterval, value: Double)], calendar: Calendar = .current) -> Activity {
        var result = Activity()
        var previous: Double?
        for point in points.sorted(by: { $0.t < $1.t }) {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: point.t))
            if let previous {
                if point.value > previous {
                    result.used[day, default: 0] += point.value - previous
                } else if previous - point.value >= resetDrop {
                    result.used[day, default: 0] += point.value
                }
                if point.value >= 99, previous < 99 { result.maxed[day, default: 0] += 1 }
            } else if point.value >= 99 {
                result.maxed[day, default: 0] += 1
            }
            previous = point.value
        }
        return result
    }

    /// One entry per day for the last `days` days (oldest first); `peak` is nil when no samples exist that day.
    static func dailyPeaks(_ samples: [HistorySample], account: UUID, days: Int = 7,
                           now: Date = .now, calendar: Calendar = .current) -> [DayPeak] {
        let mine = samples.filter { $0.account == account }
        let shortPoints = mine.compactMap { sample in sample.short.map { (t: sample.t, value: $0) } }
        let hasShort = !shortPoints.isEmpty
        let shortActivity = activity(shortPoints, calendar: calendar)
        let longActivity = activity(mine.compactMap { sample in sample.long.map { (t: sample.t, value: $0) } }, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().compactMap { offset -> DayPeak? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let values = mine.filter { $0.t >= day.timeIntervalSince1970 && $0.t < next.timeIntervalSince1970 }
                .compactMap(\.primary)
            guard let peak = values.max() else { return DayPeak(date: day, peak: nil) }
            guard hasShort else { return DayPeak(date: day, peak: peak) }
            return DayPeak(date: day, peak: peak, used: shortActivity.used[day] ?? 0,
                           windowsMaxed: shortActivity.maxed[day] ?? 0, weeklyUsed: longActivity.used[day] ?? 0)
        }
    }

    static func summary(_ peaks: [DayPeak]) -> HistorySummary {
        let withData = peaks.filter { $0.peak != nil }
        return HistorySummary(hitLimitDays: withData.filter { ($0.peak ?? 0) >= 99 }.count,
                              windowsMaxed: withData.reduce(0) { $0 + $1.windowsMaxed },
                              busiestDay: withData.max { ($0.used ?? $0.peak ?? 0) < ($1.used ?? $1.peak ?? 0) }?.date)
    }
}
