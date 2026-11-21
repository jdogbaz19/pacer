import Foundation

/// Puts accounts in the order they need attention and words the one line at the top of the panel
/// ("ChatGPT runs out in 28m. Gemini has room."). Plain data in, plain data out, so it needs no UI.
@MainActor
enum Urgency {
    /// What the panel needs to know about one account.
    struct Item: Identifiable {
        let account: Account
        let usage: UsageSnapshot?
        let signedOut: Bool
        /// What went wrong with the last check, if anything (e.g. "Can't reach claude.ai").
        let errorMessage: String?
        /// When a limit is projected to run out before it resets (now, if it already has). Nil when none will
        /// within a day, which keeps a weekly limit that is days away from crowding out the real warning.
        let hit: Date?
        /// The limit that hit belongs to is already used up.
        let isLocked: Bool
        /// When that limit resets.
        let resetsAt: Date?
        /// The highest percent across the account's two limits, or -1 with no usage.
        let peak: Double
        /// "5-hour limit" or "weekly limit": the limit that hit belongs to.
        let limitName: String?
        /// That limit's percent used.
        let limitPercent: Double?
        /// The name of the fullest limit, for "nearly full".
        let peakLimitName: String?
        /// A pace forecast actually ran for the fullest limit (it wasn't too early in the window).
        let forecastRan: Bool

        var id: UUID { account.id }
        /// The last check failed, or the account is signed out.
        var hasProblem: Bool { signedOut || errorMessage != nil }
        var label: String { account.label }
        var hasUsage: Bool { usage != nil && !signedOut }
        var needsAttention: Bool { hit != nil }
    }

    struct Hero {
        var headline: String
        var detail: String?
        /// 0 to 100, picks the dot color (green, orange or red) with the same rule as the rings.
        /// Problems (every account failing, or one failing while the rest are fine) use at least 70, which is orange.
        var level: Double
        /// Nothing can be shown because accounts are failing or signed out. The dot must not be the green "OK" one.
        var isProblem = false
        /// No account has reported yet (first launch, or just added). Not an error, so there is nothing to warn about.
        var isChecking = false
    }

    /// How far ahead a projected lockout still counts as news.
    static let horizon: TimeInterval = 24 * 3600
    /// The dot level for a problem: orange.
    static let problemLevel: Double = 70

    static func item(account: Account, usage: UsageSnapshot?, signedOut: Bool, error: String? = nil,
                     now: Date, history: [HistorySample] = []) -> Item {
        var hit: Date?
        var resets: Date?
        var locked = false
        var hitRow: LimitRow?
        var peakRow: LimitRow?
        var peakPace: PaceResult?
        var peak: Double = -1
        if !signedOut, let usage {
            for (row, isLong) in [(usage.short, false), (usage.long, true)] {
                guard let row else { continue }
                // A limit whose reset time has passed has started over; count it as empty until the next check.
                let percent = row.effectivePercent(now: now)
                let pace = row.hasReset(now: now) ? nil : PaceResult.evaluate(
                    row, now: now, recent: PaceResult.samples(from: history, account: account.id, long: isLong, now: now))
                if percent > peak || peakRow == nil { peak = percent; peakRow = row; peakPace = pace }
                var candidate: Date?
                if percent >= 100 {
                    candidate = now
                } else if let pace, pace.runsOutBeforeReset, let projected = pace.projectedHit,
                          projected.timeIntervalSince(now) <= horizon {
                    candidate = projected
                }
                if let candidate, hit == nil || candidate < hit! {
                    hit = candidate
                    resets = row.resetsAt
                    locked = percent >= 100
                    hitRow = row
                }
            }
        } else {
            peak = [usage?.short, usage?.long].compactMap { $0?.percent }.max() ?? -1
        }
        return Item(account: account, usage: usage, signedOut: signedOut, errorMessage: error, hit: hit, isLocked: locked,
                    resetsAt: resets, peak: peak,
                    limitName: hitRow.map(Headroom.windowName(for:)), limitPercent: hitRow?.percent,
                    peakLimitName: peakRow.map(Headroom.windowName(for:)), forecastRan: peakPace.map { !$0.runsOutBeforeReset } ?? false)
    }

    /// Soonest lockout first, then the fullest account; accounts with nothing to show go last. Ties keep their order.
    static func rank(_ items: [Item]) -> [Item] {
        items.enumerated().sorted { a, b in
            let (x, y) = (a.element, b.element)
            if x.hasUsage != y.hasUsage { return x.hasUsage }
            switch (x.hit, y.hit) {
            case let (p?, q?): if p != q { return p < q }
            case (_?, nil): return true
            case (nil, _?): return false
            default: break
            }
            if x.peak != y.peak { return x.peak > y.peak }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// "28m" under an hour, then "1h 7m" or "3d 6h", and "now" once the time has passed. This is the one format used for
    /// durations in sentences.
    nonisolated static func span(until date: Date, from now: Date) -> String {
        let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        let (days, hours, mins) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if days > 0 { return "\(days)d \(hours)h" }
        return "\(hours)h \(mins)m"
    }

    /// "in 28m" or "in about 28m", and plain "now" once the time has passed, so sentences never say "in now".
    nonisolated static func when(until date: Date, from now: Date, about: Bool = false) -> String {
        let text = span(until: date, from: now)
        return text == "now" ? "now" : (about ? "in about \(text)" : "in \(text)")
    }

    /// "Claude's", or "Chris'" for a name ending in s.
    private static func possessive(_ label: String) -> String { label.hasSuffix("s") ? "\(label)'" : "\(label)'s" }

    /// "Claude's 5-hour limit".
    private static func limitPhrase(_ item: Item) -> String {
        guard let name = item.limitName else { return item.label }
        return "\(possessive(item.label)) \(name)"
    }

    /// The answer to "am I OK?". `headroom` is the router's result, or nil when it is off or there is only one account.
    static func hero(items: [Item], headroom: Headroom.Result?, now: Date) -> Hero {
        let failing = items.filter(\.hasProblem)
        // Every account is failing or signed out: say so, in orange, instead of a green "Checking".
        if !items.isEmpty, failing.count == items.count {
            let anyUsage = items.contains { $0.usage != nil && !$0.signedOut }
            var detail: String? = problemDetail(failing)
            if anyUsage { detail = [detail, "Showing the last numbers it got."].compactMap { $0 }.joined(separator: " ") }
            return Hero(headline: problemHeadline(failing), detail: detail, level: problemLevel, isProblem: true)
        }
        let live = items.filter(\.hasUsage)
        guard !live.isEmpty else {
            return Hero(headline: "Checking your usage…", detail: nil, level: 0, isChecking: true)
        }
        let atRisk = live.filter(\.needsAttention)
        let problemNote = failing.isEmpty ? nil : problemHeadline(failing)

        if let first = atRisk.first, let hit = first.hit {
            var headline: String
            var parts: [String] = []
            if first.isLocked {
                headline = lockedSentence(first, now: now)
            } else {
                let left = 100 - (first.limitPercent ?? 0)
                let leftText = left < 0.5 ? "under 1% left" : "\(Int(left.rounded()))% left"
                headline = "\(limitPhrase(first)): \(leftText). At this pace it runs out \(when(until: hit, from: now, about: true))."
            }
            // Only other accounts that are also running out; the reset time, spare room and sign-in problems are on the cards.
            parts += atRisk.dropFirst().prefix(2).map { sentence($0, now: now) }
            return Hero(headline: headline, detail: parts.isEmpty ? nil : parts.joined(separator: " "),
                        level: first.isLocked ? 100 : max(first.peak, 70))
        }

        let top = live.max { $0.peak < $1.peak } ?? live[0]
        var headline: String
        if top.peak >= 85 {
            let name = top.peakLimitName.map { "\(possessive(top.label)) \($0)" } ?? top.label
            let used = "\(Int(top.peak.rounded()))%"
            // Only claim it will last when a forecast actually ran.
            headline = top.forecastRan
                ? "\(name) is nearly full (\(used)), but on pace to last until it resets."
                : "\(name) is nearly full (\(used))."
        } else if let problemNote {
            headline = "\(problemNote) " + (live.count == 1 ? "The other account is on pace." : "Everything else is on pace.")
        } else {
            headline = live.count == 1 ? "You're on pace." : "Everything is on pace."
        }
        return Hero(headline: headline, detail: nil,
                    level: failing.isEmpty ? top.peak : max(top.peak, problemLevel), isProblem: !failing.isEmpty)
    }

    // MARK: Problems

    /// One failing account in a sentence: "Claude is signed out." or "Can't reach the Gemini app."
    private static func problemSentence(_ item: Item) -> String {
        if item.signedOut || item.errorMessage == "Signed out" { return "\(item.label) is signed out." }
        let message = (item.errorMessage ?? "Can't get usage").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        if message.hasPrefix("Can't reach") { return message + "." }
        return "\(item.label): \(message)."
    }

    private static func problemHeadline(_ failing: [Item]) -> String {
        if failing.count == 1, let only = failing.first { return problemSentence(only) }
        if failing.allSatisfy({ $0.signedOut }) { return "\(failing.count) accounts are signed out." }
        return "Can't get usage for \(failing.count) accounts."
    }

    /// The reason for each, when the headline lumps several accounts together.
    private static func problemDetail(_ failing: [Item]) -> String? {
        if failing.count == 1, let only = failing.first {
            return (only.signedOut || only.errorMessage == "Signed out") ? "Sign in to see its usage." : nil
        }
        return failing.prefix(3).map(problemSentence).joined(separator: " ")
    }

    private static func lockedSentence(_ item: Item, now: Date) -> String {
        let name = limitPhrase(item)
        guard let reset = item.resetsAt else { return "\(name) is used up." }
        return "\(name) is used up. It resets \(when(until: reset, from: now))."
    }

    /// The clock time something happens, with the day when it isn't today: "at 11:40 PM", "tomorrow at 1:10 AM",
    /// "Mon at 9:00 AM". Follows the Mac's 12- or 24-hour setting.
    nonisolated static func clock(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return "at \(time)" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow at \(time)"
        }
        if date.timeIntervalSince(now) < 6 * 86_400 { return "\(date.formatted(.dateTime.weekday(.abbreviated))) at \(time)" }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
    }

    /// A short line about an account that is on course to run out.
    private static func sentence(_ item: Item, now: Date) -> String {
        if item.isLocked { return lockedSentence(item, now: now) }
        guard let hit = item.hit else { return "" }
        var text = "\(limitPhrase(item)) runs out \(when(until: hit, from: now, about: true))"
        if let reset = item.resetsAt, reset.timeIntervalSince(hit) >= 60 {
            text += ", before it resets \(clock(reset, now: now))"
        }
        return text + "."
    }
}
