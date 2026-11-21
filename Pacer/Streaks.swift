import Foundation

// MARK: - Pure logic (week math, outcomes, streak counting, nudge)

/// How a finished week went for the weekly (long) limit.
enum WeekOutcome: Equatable {
    case clean   // weekly peak under 85%
    case near    // 85% to under 99%
    case hit     // 99% or more

    static func classify(longPeak: Double) -> WeekOutcome {
        longPeak >= 99 ? .hit : (longPeak >= 85 ? .near : .clean)
    }

    /// Near misses keep the streak going; only a hit breaks it.
    var keepsStreak: Bool { self != .hit }
}

/// The highest usage seen in one calendar week (Monday to Sunday) for one account.
///
/// The week is identified by the calendar date of its Monday ("yyyy-MM-dd", Gregorian), not by an instant, so it
/// doesn't move when the Mac's time zone changes. Files written by builds up to 23 stored `weekStart` as seconds
/// since 1970; those are converted when read (see `Streaks.legacyKey`). The file still writes a `weekStart` too, so
/// an older build can read it.
struct WeekPeak: Codable, Equatable {
    /// Monday's date as "yyyy-MM-dd".
    var week: String
    var longPeak: Double?
    var shortPeak: Double?

    init(week: String, longPeak: Double?, shortPeak: Double?) {
        self.week = week
        self.longPeak = longPeak
        self.shortPeak = shortPeak
    }

    /// Old style: the week given as an instant (midnight Monday, in the current time zone).
    init(weekStart: TimeInterval, longPeak: Double?, shortPeak: Double?) {
        self.init(week: Streaks.legacyKey(instant: weekStart), longPeak: longPeak, shortPeak: shortPeak)
    }

    private enum CodingKeys: String, CodingKey { case week, weekStart, longPeak, shortPeak }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let key = try c.decodeIfPresent(String.self, forKey: .week) {
            guard Streaks.date(forKey: key) != nil else {
                throw DecodingError.dataCorruptedError(forKey: .week, in: c, debugDescription: "Not a date: \(key)")
            }
            week = key
        } else {
            // Written before the time zone fix: an instant. Convert it to a date.
            week = Streaks.legacyKey(instant: try c.decode(TimeInterval.self, forKey: .weekStart))
        }
        longPeak = try c.decodeIfPresent(Double.self, forKey: .longPeak)
        shortPeak = try c.decodeIfPresent(Double.self, forKey: .shortPeak)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(week, forKey: .week)
        if let start = Streaks.date(forKey: week) { try c.encode(start.timeIntervalSince1970, forKey: .weekStart) }
        try c.encodeIfPresent(longPeak, forKey: .longPeak)
        try c.encodeIfPresent(shortPeak, forKey: .shortPeak)
    }
}

/// One block in the strip of recent weeks. `outcome == nil` means no data was recorded for that week.
struct WeekCell: Identifiable, Equatable {
    let start: Date
    let outcome: WeekOutcome?
    var id: Date { start }
}

struct StreakSummary: Equatable {
    /// Completed weeks in a row without hitting the weekly limit.
    var count: Int
    /// Start (Monday) of the oldest week in the streak, nil when the streak is 0.
    var since: Date?
    /// The last 10 completed weeks, oldest first.
    var recent: [WeekCell]
    /// False until at least one full week has been recorded.
    var hasCompletedWeek: Bool
    /// The week in progress.
    var currentWeekStart: Date
    var currentLongPeak: Double?
    var currentShortPeak: Double?
    /// Outcome of the most recent completed week, when recorded.
    var lastWeek: WeekOutcome?
    /// True when this week's weekly peak has already reached the limit (99% or more), which ends the streak now.
    /// `count` and `since` still describe the weeks that ran up to it.
    var hitThisWeek: Bool { (currentLongPeak ?? 0) >= 99 }
    /// The streak as it stands today: 0 once this week's limit was hit, otherwise `count`.
    var currentStreak: Int { hitThisWeek ? 0 : count }
}

/// A weekly limit that is on track to leave a lot of quota unused.
struct UseItNudge: Equatable {
    let title: String
    let percent: Double
    let resetsAt: Date
    /// Projected share of the week's quota left unused at the reset (0 to 100).
    let unusedPercent: Double
}

enum Streaks {
    static let weekSeconds: Double = 7 * 86_400
    static let recentCount = 10
    static let nudgeMinimumUnused = 30.0

    /// A Gregorian calendar in `calendar`'s time zone with weeks starting on Monday, whatever the user's locale or
    /// calendar says. Week keys are always Gregorian dates.
    static func mondayCalendar(_ calendar: Calendar = .current) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = calendar.timeZone
        cal.locale = Locale(identifier: "en_US_POSIX")
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        return cal
    }

    /// "yyyy-MM-dd" for the calendar day `date` falls on in `calendar`'s time zone.
    static func weekKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = mondayCalendar(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Midnight, in `calendar`'s time zone, on the date written as "yyyy-MM-dd". Nil when it isn't a date.
    static func date(forKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        let cal = mondayCalendar(calendar)
        guard let date = cal.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        return back.year == y && back.month == m && back.day == d ? date : nil
    }

    /// Converts a week saved as an instant (builds up to 23) into a Monday date. The instant was midnight Monday
    /// where it was recorded; read in a zone further west it lands on Sunday evening, so a Sunday means the
    /// following Monday.
    static func legacyKey(instant: TimeInterval, calendar: Calendar = .current) -> String {
        let cal = mondayCalendar(calendar)
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: instant))
        let target = cal.component(.weekday, from: day) == 1 ? (cal.date(byAdding: .day, value: 1, to: day) ?? day) : day
        return weekKey(weekStart(for: target, calendar: calendar), calendar: calendar)
    }

    /// Midnight on the Monday that starts the week containing `date`.
    static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        let cal = mondayCalendar(calendar)
        return cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    static func addWeeks(_ weeks: Int, to start: Date, calendar: Calendar = .current) -> Date {
        mondayCalendar(calendar).date(byAdding: .weekOfYear, value: weeks, to: start)
            ?? start.addingTimeInterval(Double(weeks) * weekSeconds)
    }

    /// Raises `peak` to include the given percentages. Returns true when something changed.
    @discardableResult
    static func merge(_ peak: inout WeekPeak, long: Double?, short: Double?) -> Bool {
        var changed = false
        if let long, long > (peak.longPeak ?? -1) { peak.longPeak = long; changed = true }
        if let short, short > (peak.shortPeak ?? -1) { peak.shortPeak = short; changed = true }
        return changed
    }

    /// Weeks keyed by their normalized Monday, merging any records that fall in the same week
    /// (for example after the time zone changed).
    static func byWeek(_ weeks: [WeekPeak], calendar: Calendar = .current) -> [Date: WeekPeak] {
        var result: [Date: WeekPeak] = [:]
        for week in weeks {
            guard let day = date(forKey: week.week, calendar: calendar) else { continue }
            let start = weekStart(for: day, calendar: calendar)
            var merged = result[start] ?? WeekPeak(week: weekKey(start, calendar: calendar), longPeak: nil, shortPeak: nil)
            merge(&merged, long: week.longPeak, short: week.shortPeak)
            result[start] = merged
        }
        return result
    }

    /// Builds per-week peaks from saved history samples (one-time backfill).
    static func backfill(_ samples: [HistorySample], calendar: Calendar = .current) -> [UUID: [WeekPeak]] {
        var grouped: [UUID: [Date: WeekPeak]] = [:]
        for sample in samples {
            let start = weekStart(for: Date(timeIntervalSince1970: sample.t), calendar: calendar)
            var peak = grouped[sample.account]?[start]
                ?? WeekPeak(week: weekKey(start, calendar: calendar), longPeak: nil, shortPeak: nil)
            merge(&peak, long: sample.long, short: sample.short)
            grouped[sample.account, default: [:]][start] = peak
        }
        return grouped.mapValues { $0.values.sorted { $0.week < $1.week } }
    }

    /// Streak, recent-weeks strip and current-week peaks for one account.
    static func summary(weeks: [WeekPeak], now: Date, calendar: Calendar = .current) -> StreakSummary {
        let weeksByStart = byWeek(weeks, calendar: calendar)
        let current = weekStart(for: now, calendar: calendar)

        func outcome(_ start: Date) -> WeekOutcome? {
            weeksByStart[start]?.longPeak.map(WeekOutcome.classify(longPeak:))
        }

        let recent = (1...recentCount).reversed().map { back -> WeekCell in
            let start = addWeeks(-back, to: current, calendar: calendar)
            return WeekCell(start: start, outcome: outcome(start))
        }

        // Walk back from last week. A week with no data ends the streak, because it can't be vouched for.
        let earliest = weeksByStart.keys.min() ?? current
        var count = 0
        var since: Date?
        var back = 1
        while true {
            let start = addWeeks(-back, to: current, calendar: calendar)
            guard start >= earliest, let result = outcome(start), result.keepsStreak else { break }
            count += 1
            since = start
            back += 1
        }

        let hasCompleted = weeksByStart.contains { $0.key < current && $0.value.longPeak != nil }
        let now = weeksByStart[current]
        return StreakSummary(count: count, since: since, recent: recent, hasCompletedWeek: hasCompleted,
                             currentWeekStart: current, currentLongPeak: now?.longPeak,
                             currentShortPeak: now?.shortPeak,
                             lastWeek: outcome(addWeeks(-1, to: current, calendar: calendar)))
    }

    /// Picks the weekly row with the most quota projected to go unused, when that is at least 30%.
    /// The projection continues the average pace so far until the reset.
    static func nudge(rows: [LimitRow], now: Date) -> UseItNudge? {
        var best: UseItNudge?
        for row in rows where row.windowSeconds == weekSeconds {
            guard let reset = row.resetsAt else { continue }
            let left = reset.timeIntervalSince(now)
            let elapsed = weekSeconds - left
            // Too early in the week gives noisy projections.
            guard left > 0, elapsed >= 12 * 3600, row.percent < 100 else { continue }
            let rate = row.percent / elapsed
            let projected = min(100, row.percent + rate * left)
            let unused = 100 - projected
            guard unused >= nudgeMinimumUnused, unused > (best?.unusedPercent ?? 0) else { continue }
            best = UseItNudge(title: row.title, percent: row.percent, resetsAt: reset, unusedPercent: unused)
        }
        return best
    }

    /// Midnight at the start of the next day.
    static func tomorrow(from now: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
    }
}

// MARK: - Persistence

/// What is saved in streaks.json.
struct StreakFile: Codable, Equatable {
    /// Per account (UUID string), one entry per week, oldest first.
    var weeks: [String: [WeekPeak]] = [:]
    /// Set once the saved history has been folded in.
    var backfilled = false
    /// 2 = weeks are saved as dates. Missing in files from builds up to 23, whose weeks are instants.
    var version: Int? = nil

    static let currentVersion = 2
}

/// Keeps one peak per account per calendar week, for good (history itself only keeps 30 days).
@MainActor
final class StreakStore: ObservableObject {
    static let shared = StreakStore()

    @Published private(set) var file: StreakFile
    private let url: URL

    nonisolated static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pacer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("streaks.json")
    }

    /// `history` is folded in on first load only; pass nil to read it from the saved history file.
    init(url: URL = StreakStore.fileURL, history: [HistorySample]? = nil) {
        self.url = url
        var loaded = StreakFile()
        var needsSave = false
        if let data = try? Data(contentsOf: url), !data.isEmpty {
            if let decoded = try? JSONDecoder().decode(StreakFile.self, from: data) {
                loaded = decoded
                // Weeks saved as instants were converted to dates while decoding; write them back as dates.
                if decoded.version != StreakFile.currentVersion {
                    // Two old entries can land on the same Monday after the conversion: merge them.
                    loaded.weeks = decoded.weeks.mapValues { Streaks.byWeek($0).values.sorted { $0.week < $1.week } }
                    needsSave = true
                }
            } else {
                // Don't silently replace a file we can't read: keep it beside the new one.
                let bad = url.appendingPathExtension("bad")
                try? FileManager.default.removeItem(at: bad)
                try? FileManager.default.copyItem(at: url, to: bad)
                needsSave = true
            }
        }
        loaded.version = StreakFile.currentVersion
        if !loaded.backfilled {
            for (account, weeks) in Streaks.backfill(history ?? HistoryStore.load()) {
                let merged = Streaks.byWeek((loaded.weeks[account.uuidString] ?? []) + weeks)
                loaded.weeks[account.uuidString] = merged.values.sorted { $0.week < $1.week }
            }
            loaded.backfilled = true
            needsSave = true
        }
        file = loaded
        if needsSave { save() }
    }

    /// Call after each usage refresh. Updates the current week's peaks for the account.
    static func record(account: UUID, usage: UsageSnapshot, now: Date = .now) {
        shared.record(account: account, usage: usage, now: now)
    }

    func record(account: UUID, usage: UsageSnapshot, now: Date = .now) {
        // The 5-hour and weekly limits, even when a Claude account's rings show another limit (e.g. Fable).
        let long = usage.historyLong?.percent, short = usage.historyShort?.percent
        guard long != nil || short != nil else { return }
        let start = Streaks.weekStart(for: now)
        var weeks = file.weeks[account.uuidString] ?? []
        var changed = false
        let key = Streaks.weekKey(start)
        if let index = weeks.firstIndex(where: { $0.week == key }) {
            changed = Streaks.merge(&weeks[index], long: long, short: short)
        } else {
            var peak = WeekPeak(week: key, longPeak: nil, shortPeak: nil)
            Streaks.merge(&peak, long: long, short: short)
            weeks.append(peak)
            weeks.sort { $0.week < $1.week }
            changed = true
        }
        guard changed else { return }
        file.weeks[account.uuidString] = weeks
        save()
    }

    func summary(for account: UUID, now: Date) -> StreakSummary {
        Streaks.summary(weeks: file.weeks[account.uuidString] ?? [], now: now)
    }

    /// Forgets an account's weeks (when the account is removed).
    func remove(account: UUID) {
        guard file.weeks.removeValue(forKey: account.uuidString) != nil else { return }
        save()
    }

    /// Forgets every account's weeks and deletes the saved file.
    func eraseAll() {
        file = StreakFile(backfilled: true, version: StreakFile.currentVersion)
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.appendingPathExtension("bad"))
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(file) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
