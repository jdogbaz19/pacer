import Foundation

struct UsageWindow: Decodable {
    let utilization: Double?
    let resetsAt: Date?

    init(utilization: Double?, resetsAt: Date?) { self.utilization = utilization; self.resetsAt = resetsAt }

    enum CodingKeys: String, CodingKey { case utilization, resetsAt = "resets_at" }
}

struct UsageResponse: Decodable {
    let fiveHour: UsageWindow?
    let sevenDay: UsageWindow?
    let sevenDayOpus: UsageWindow?
    let sevenDaySonnet: UsageWindow?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour", sevenDay = "seven_day"
        case sevenDayOpus = "seven_day_opus", sevenDaySonnet = "seven_day_sonnet"
    }

    static func decode(_ data: Data) throws -> UsageResponse {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        return try decoder.decode(UsageResponse.self, from: data)
    }
}

extension JSONDecoder.DateDecodingStrategy {
    /// ISO 8601 times, with or without fractional seconds.
    static let flexibleISO8601: Self = .custom { d in
        let s = try d.singleValueContainer().decode(String.self)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: s) { return date }
        f.formatOptions = [.withInternetDateTime]
        if let date = f.date(from: s) { return date }
        throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: s))
    }
}

enum UsageError: Error {
    case signedOut, challenge, rateLimited, http(Int), network, unexpected, appNotRunning, appRefused

    /// What to show for this error on an account of `provider`.
    func message(for provider: Provider) -> String {
        switch self {
        case .signedOut: "Signed out"
        case .challenge: "\(provider.rawValue) asked for a check. Choose Sign In to continue"
        case .rateLimited: "Rate limited. Backing off"
        case .http(let code): "Server error (\(code))"
        case .network: "Can't reach \(provider.spec.host)"
        case .unexpected: "Unexpected response from \(provider.spec.host)"
        case .appNotRunning: "Can't reach the \(provider.rawValue) app"
        case .appRefused: "The \(provider.rawValue) app didn't share its usage. Try quitting and reopening it"
        }
    }
}

enum Provider: String, CaseIterable, Identifiable, Codable {
    case claude = "Claude", chatgpt = "ChatGPT", gemini = "Gemini"
    /// The chat limits on gemini.google.com/usage, a separate quota from the Gemini app's model groups (`.gemini`).
    case geminiChat = "Gemini Chat"
    var id: String { rawValue }
    var isAvailable: Bool { true }
}

/// One limit shown in the menu: a percentage used and when it resets.
struct LimitRow {
    let title: String
    let percent: Double
    let resetsAt: Date?
    /// Length of the window this limit covers, when the provider says (used for pace).
    var windowSeconds: Double? = nil
    /// Claude only: the usage feed's name for this limit ("five_hour", "seven_day", "seven_day_fable", ...), which the
    /// ring choice saves.
    var key: String? = nil
    /// How a sentence names this limit when its length alone doesn't ("weekly Fable limit").
    var phrase: String? = nil
}

/// Which of an account's limits the two rings show, as `LimitRow.key`s. Nil keeps the default (5-hour outside, weekly
/// inside).
struct RingChoice: Codable, Equatable {
    var outer: String?
    var inner: String?
}

/// A named set of limits, e.g. Gemini's "Claude and GPT models" with its 5-hour and weekly limits.
struct LimitGroup {
    let name: String
    let rows: [LimitRow]

    /// The 5-hour limit (outer ring) and the weekly limit (inner ring).
    var short: LimitRow? { rows.first { $0.windowSeconds != 7 * 86_400 } }
    var long: LimitRow? { rows.first { $0.windowSeconds == 7 * 86_400 } }
}

/// Provider-neutral usage. `short` drives the outer ring, `long` the inner ring.
struct UsageSnapshot {
    var short: LimitRow?
    var long: LimitRow?
    var extras: [LimitRow] = []
    /// Gemini only: the model groups and their limits, and which group `short`/`long` come from.
    var groups: [LimitGroup] = []
    var group: String?
    /// Claude only: every limit the rings can show, in menu order.
    var choices: [LimitRow] = []
    /// The 5-hour and weekly (all models) limits, kept for history and streaks whatever the rings show. Nil when
    /// they're the same as `short` and `long`.
    var standard: (short: LimitRow?, long: LimitRow?)?

    /// The limits history and streaks record: the 5-hour and weekly ones, even when the rings show something else.
    var historyShort: LimitRow? { standard.map { $0.short } ?? short }
    var historyLong: LimitRow? { standard.map { $0.long } ?? long }

    /// The window whose reset time is shown as the countdown.
    var primary: LimitRow? { short ?? long }
    var rows: [LimitRow] { [short, long].compactMap { $0 } + extras }

    init(short: LimitRow?, long: LimitRow?, extras: [LimitRow] = []) {
        self.short = short; self.long = long; self.extras = extras
    }

    static func parse(_ provider: Provider, body: String, group: String? = nil, rings: RingChoice? = nil) throws -> UsageSnapshot {
        switch provider {
        case .claude: return try claude(Data(body.utf8), rings: rings)
        case .chatgpt: return try chatgpt(Data(body.utf8))
        case .gemini:
            // From the Gemini Mac app when it's on this Mac (see GeminiAppQuota), otherwise from the website.
            let data = Data(body.utf8)
            return try geminiApp(data, group: group) ?? gemini(data, group: group)
        case .geminiChat: return try gemini(Data(body.utf8), group: group)
        }
    }

    /// One entry of Claude's usage feed, or nil for an entry that isn't a limit (a number, or another shape).
    private struct LossyWindow: Decodable {
        let window: UsageWindow?
        init(from decoder: Decoder) throws { window = try? UsageWindow(from: decoder) }
    }

    static let claudeShortKey = "five_hour", claudeLongKey = "seven_day"

    /// One entry of the feed's "limits" list: the session limit, the weekly limit, or a weekly limit for one model
    /// (`scope.model.display_name`, e.g. "Fable").
    private struct ClaudeLimit: Decodable {
        struct Scope: Decodable {
            struct Model: Decodable {
                let displayName: String?
                enum CodingKeys: String, CodingKey { case displayName = "display_name" }
            }
            let model: Model?
        }
        let group: String?
        let percent: Double?
        let resetsAt: Date?
        let scope: Scope?
        enum CodingKeys: String, CodingKey { case group, percent, scope, resetsAt = "resets_at" }

        /// The same name the older per-limit fields use: "five_hour", "seven_day", or "seven_day_fable" for a model.
        var key: String? {
            let base: String
            switch group {
            case "session": base = UsageSnapshot.claudeShortKey
            case "weekly": base = UsageSnapshot.claudeLongKey
            default: return nil
            }
            guard let scope else { return base }
            guard let name = scope.model?.displayName, !name.isEmpty else { return nil }   // a scope Pacer can't name
            let slug = name.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: "_")
            return slug.isEmpty ? nil : "\(base)_\(slug)"
        }
    }
    private struct LossyLimit: Decodable {
        let limit: ClaudeLimit?
        init(from decoder: Decoder) throws { limit = try? ClaudeLimit(from: decoder) }
    }
    private struct ClaudeLimits: Decodable { let limits: [LossyLimit]? }

    /// Reads every limit in Claude's usage feed: the 5-hour and weekly limits, plus any per-model weekly limit it
    /// reports (Fable, Opus, Sonnet, ...). `rings` picks which two the rings show; the rest are listed as extras.
    static func claude(_ data: Data, rings: RingChoice? = nil) throws -> UsageSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        let entries = try decoder.decode([String: LossyWindow?].self, from: data)
        var rows = entries.compactMap { key, value in value?.window.flatMap { claudeRow(key: key, window: $0) } }
        // Newer feeds list every limit under "limits", which is the only place a per-model limit such as Fable appears.
        for limit in (try? decoder.decode(ClaudeLimits.self, from: data))?.limits?.compactMap(\.limit) ?? [] {
            guard let key = limit.key, !rows.contains(where: { $0.key == key }),
                  let row = claudeRow(key: key, window: UsageWindow(utilization: limit.percent, resetsAt: limit.resetsAt))
            else { continue }
            rows.append(row)
        }
        rows.sort { claudeOrder($0.key ?? "") < claudeOrder($1.key ?? "") }
        func find(_ key: String?) -> LimitRow? { key.flatMap { k in rows.first { $0.key == k } } }

        let short = find(rings?.outer) ?? find(claudeShortKey) ?? rows.first
        var long = find(rings?.inner) ?? find(claudeLongKey)
        if long?.key == short?.key {
            // Both rings asked for the same limit (or it's all there is): give the inner ring a different one.
            long = [find(claudeLongKey), find(claudeShortKey)].compactMap { $0 }.first { $0.key != short?.key }
                ?? rows.first { $0.key != short?.key }
        }
        let shown = Set([short?.key, long?.key].compactMap { $0 })
        var snapshot = UsageSnapshot(short: short, long: long, extras: rows.filter { !shown.contains($0.key ?? "") })
        snapshot.choices = rows
        let standard = (short: find(claudeShortKey), long: find(claudeLongKey))
        if standard.short?.key != short?.key || standard.long?.key != long?.key { snapshot.standard = standard }
        return snapshot
    }

    private static func claudeRow(key: String, window: UsageWindow) -> LimitRow? {
        guard let percent = window.utilization else { return nil }
        switch key {
        case claudeShortKey:
            return LimitRow(title: "5-hour session", percent: percent, resetsAt: window.resetsAt, windowSeconds: 5 * 3600, key: key)
        case claudeLongKey:
            return LimitRow(title: "Weekly (all models)", percent: percent, resetsAt: window.resetsAt, windowSeconds: 7 * 86_400, key: key)
        default:
            // Per-model limits: "seven_day_fable" (from the "limits" list) is "Weekly Fable". Apps connected to Claude aren't a model limit.
            let weekly = key.hasPrefix(claudeLongKey + "_"), fiveHour = key.hasPrefix(claudeShortKey + "_")
            guard weekly || fiveHour, key != "seven_day_oauth_apps" else { return nil }
            let model = weekly ? String(key.dropFirst(claudeLongKey.count + 1))
                : fiveHour ? String(key.dropFirst(claudeShortKey.count + 1)) : key
            let name = model.split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            return LimitRow(title: weekly ? "Weekly \(name)" : fiveHour ? "5-hour \(name)" : name, percent: percent,
                            resetsAt: window.resetsAt, windowSeconds: weekly ? 7 * 86_400 : fiveHour ? 5 * 3600 : nil,
                            key: key, phrase: weekly ? "weekly \(name) limit" : fiveHour ? "5-hour \(name) limit" : "\(name) limit")
        }
    }

    /// Menu order: 5-hour, weekly, then Fable, Opus, Sonnet and anything else by name.
    private static func claudeOrder(_ key: String) -> String {
        let known = [claudeShortKey, claudeLongKey, "seven_day_fable", "seven_day_opus", "seven_day_sonnet"]
        if let index = known.firstIndex(of: key) { return "\(index)" }
        return "9" + key
    }

    private struct ChatGPTWindow: Decodable {
        let usedPercent: Double?
        let limitWindowSeconds: Double?
        let resetAt: Double?
        enum CodingKeys: String, CodingKey {
            case usedPercent = "used_percent", limitWindowSeconds = "limit_window_seconds", resetAt = "reset_at"
        }
    }
    private struct ChatGPTUsage: Decodable {
        struct RateLimit: Decodable {
            let primaryWindow: ChatGPTWindow?
            let secondaryWindow: ChatGPTWindow?
            enum CodingKeys: String, CodingKey { case primaryWindow = "primary_window", secondaryWindow = "secondary_window" }
        }
        let rateLimit: RateLimit?
        enum CodingKeys: String, CodingKey { case rateLimit = "rate_limit" }
    }

    private static func chatgpt(_ data: Data) throws -> UsageSnapshot {
        let usage = try JSONDecoder().decode(ChatGPTUsage.self, from: data)
        let windows = [usage.rateLimit?.primaryWindow, usage.rateLimit?.secondaryWindow]
            .compactMap { $0 }
            .filter { $0.usedPercent != nil }
            .sorted { ($0.limitWindowSeconds ?? 0) < ($1.limitWindowSeconds ?? 0) }
        let rows = windows.map { window in
            LimitRow(title: title(forSeconds: window.limitWindowSeconds), percent: window.usedPercent ?? 0,
                     resetsAt: window.resetAt.map { Date(timeIntervalSince1970: $0) },
                     windowSeconds: window.limitWindowSeconds)
        }
        switch (rows.count, windows.first?.limitWindowSeconds ?? 0) {
        case (0, _): throw UsageError.unexpected
        case (1, let seconds) where seconds <= 2 * 86400: return UsageSnapshot(short: rows[0], long: nil)
        case (1, _): return UsageSnapshot(short: nil, long: rows[0])
        default: return UsageSnapshot(short: rows[0], long: rows[1])
        }
    }

    private static func title(forSeconds seconds: Double?) -> String {
        guard let seconds else { return "Limit" }
        switch seconds {
        case 17_000...19_000: return "5-hour session"
        case 600_000...610_000: return "Weekly"
        case 2_500_000...2_700_000: return "Monthly"
        case ..<86_400: return "\(Int((seconds / 3600).rounded()))-hour limit"
        default: return "\(Int((seconds / 86_400).rounded()))-day limit"
        }
    }
}

extension UsageSnapshot {
    /// `resetEpoch` (seconds) is the exact reset time from Google's usage call when it agreed with the page; otherwise `reset` is the page's text.
    private struct GeminiLimit: Decodable { let label: String; let percent: Double; let reset: String?; let resetEpoch: Double? }
    private struct GeminiGroup: Decodable { let name: String; let limits: [GeminiLimit] }
    private struct GeminiPage: Decodable { let groups: [GeminiGroup] }

    /// Reads the text of gemini.google.com/usage: the chat limits ("Current usage" over 5 hours, and weekly). When the
    /// page lists several groups of limits, `group` picks which one drives the rings (the first when nil or unknown).
    static func gemini(_ data: Data, group: String? = nil, now: Date = .now) throws -> UsageSnapshot {
        guard let page = try? JSONDecoder().decode(GeminiPage.self, from: data), let first = page.groups.first
        else { throw UsageError.unexpected }
        let chosen = page.groups.first { $0.name == group } ?? first
        func row(_ limit: GeminiLimit?) -> LimitRow? {
            guard let limit else { return nil }
            let weekly = limit.label.lowercased().contains("weekly")
            // The page calls its 5-hour window "Current usage" ("Your usage over a 5-hour window").
            let fiveHour = limit.label.lowercased().hasPrefix("5") || limit.label.lowercased() == "current usage"
            return LimitRow(title: weekly ? "Weekly limit" : fiveHour ? "5-hour limit" : limit.label, percent: limit.percent,
                            resetsAt: limit.resetEpoch.map { Date(timeIntervalSince1970: $0) }
                                ?? limit.reset.flatMap { geminiResetDate($0, now: now) },
                            windowSeconds: weekly ? 7 * 86_400 : fiveHour ? 5 * 3600 : nil)
        }
        let long = chosen.limits.first { $0.label.lowercased().contains("weekly") }
        let short = chosen.limits.first { !$0.label.lowercased().contains("weekly") }
        var snapshot = UsageSnapshot(short: row(short), long: row(long))
        snapshot.groups = page.groups.map { group in LimitGroup(name: group.name, rows: group.limits.compactMap(row)) }
        snapshot.group = chosen.name
        return snapshot
    }

    /// Parses "at 11:50 PM" (next occurrence) or "Nov 3 at 10:50 AM" (the closest of last, this or next year).
    static func geminiResetDate(_ text: String, now: Date = .now, calendar: Calendar = .current) -> Date? {
        var s = text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if s.lowercased().hasPrefix("in ") {
            // "in 6d 22h", "in 3h 28m", "in 37m"
            var seconds = 0.0
            for match in s.matches(of: /(\d+)\s*([dhm])/) {
                let n = Double(match.1) ?? 0
                seconds += n * (match.2 == "d" ? 86_400 : match.2 == "h" ? 3600 : 60)
            }
            // The page's wording shifts by a minute from check to check, so settle on a whole minute.
            return seconds > 0 ? Date(timeIntervalSince1970: ((now.timeIntervalSince1970 + seconds) / 60).rounded() * 60) : nil
        }
        if s.lowercased().hasPrefix("at ") { s = String(s.dropFirst(3)) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone

        f.dateFormat = "h:mm a"
        if let time = f.date(from: s) {
            let t = calendar.dateComponents([.hour, .minute], from: time)
            return calendar.nextDate(after: now, matching: t, matchingPolicy: .nextTime)
        }
        f.dateFormat = "MMM d 'at' h:mm a"
        if let monthDay = f.date(from: s) {
            var c = calendar.dateComponents([.month, .day, .hour, .minute], from: monthDay)
            // The page gives no year: take last year, this year or next year, whichever lands closest to now.
            let year = calendar.component(.year, from: now)
            let candidates = [year - 1, year, year + 1].compactMap { y -> Date? in
                c.year = y
                guard let date = calendar.date(from: c), calendar.component(.day, from: date) == c.day else { return nil }   // no Feb 29
                return date
            }
            return candidates.min { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }
        }
        return nil
    }
}
