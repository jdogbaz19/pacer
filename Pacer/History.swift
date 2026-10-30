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
    var id: Date { date }
}

struct HistorySummary {
    let hitLimitDays: Int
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

    static func save(_ samples: [HistorySample]) {
        guard let data = try? JSONEncoder().encode(samples) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Adds a sample (skipping near-duplicates within a minute) and drops anything older than 30 days.
    static func appending(_ samples: [HistorySample], _ sample: HistorySample) -> [HistorySample] {
        let cutoff = sample.t - Double(keepDays) * 86_400
        var kept = samples.filter { $0.t >= cutoff }
        if let last = kept.last(where: { $0.account == sample.account }),
           sample.t - last.t < 60, last.short == sample.short, last.long == sample.long { return kept }
        kept.append(sample)
        return kept
    }

    /// One entry per day for the last `days` days (oldest first); `peak` is nil when no samples exist that day.
    static func dailyPeaks(_ samples: [HistorySample], account: UUID, days: Int = 7,
                           now: Date = .now, calendar: Calendar = .current) -> [DayPeak] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).reversed().compactMap { offset -> DayPeak? in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let values = samples.filter { $0.account == account && $0.t >= day.timeIntervalSince1970 && $0.t < next.timeIntervalSince1970 }
                .compactMap(\.primary)
            return DayPeak(date: day, peak: values.max())
        }
    }

    static func summary(_ peaks: [DayPeak]) -> HistorySummary {
        let withData = peaks.filter { $0.peak != nil }
        return HistorySummary(hitLimitDays: withData.filter { ($0.peak ?? 0) >= 99 }.count,
                              busiestDay: withData.max { ($0.peak ?? 0) < ($1.peak ?? 0) }?.date)
    }
}
