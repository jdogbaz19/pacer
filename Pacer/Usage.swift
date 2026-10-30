import Foundation

struct UsageWindow: Decodable {
    let utilization: Double?
    let resetsAt: Date?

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
        decoder.dateDecodingStrategy = .custom { d in
            let s = try d.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: s))
        }
        return try decoder.decode(UsageResponse.self, from: data)
    }
}

enum UsageError: LocalizedError {
    case signedOut, challenge, rateLimited, http(Int), network, unexpected

    var errorDescription: String? {
        switch self {
        case .signedOut: "Signed out"
        case .challenge: "Claude asked for a check. Choose Sign In to continue"
        case .rateLimited: "Rate limited. Backing off"
        case .http(let code): "Server error (\(code))"
        case .network: "Can't reach claude.ai"
        case .unexpected: "Unexpected response from claude.ai"
        }
    }
}

enum Provider: String, CaseIterable, Identifiable, Codable {
    case claude = "Claude", chatgpt = "ChatGPT", gemini = "Gemini"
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
}

/// Provider-neutral usage. `short` drives the outer ring, `long` the inner ring.
struct UsageSnapshot {
    var short: LimitRow?
    var long: LimitRow?
    var extras: [LimitRow] = []

    /// The window whose reset time is shown as the countdown.
    var primary: LimitRow? { short ?? long }
    var rows: [LimitRow] { [short, long].compactMap { $0 } + extras }

    init(short: LimitRow?, long: LimitRow?, extras: [LimitRow] = []) {
        self.short = short; self.long = long; self.extras = extras
    }

    static func parse(_ provider: Provider, body: String) throws -> UsageSnapshot {
        switch provider {
        case .claude: return try claude(Data(body.utf8))
        case .chatgpt: return try chatgpt(Data(body.utf8))
        case .gemini: return try gemini(Data(body.utf8))
        }
    }

    private static func claude(_ data: Data) throws -> UsageSnapshot {
        let usage = try UsageResponse.decode(data)
        func row(_ title: String, _ window: UsageWindow?, seconds: Double) -> LimitRow? {
            window?.utilization.map { LimitRow(title: title, percent: $0, resetsAt: window?.resetsAt, windowSeconds: seconds) }
        }
        return UsageSnapshot(
            short: row("5-hour session", usage.fiveHour, seconds: 5 * 3600),
            long: row("Weekly (all models)", usage.sevenDay, seconds: 7 * 86_400),
            extras: [row("Weekly Opus", usage.sevenDayOpus, seconds: 7 * 86_400),
                     row("Weekly Sonnet", usage.sevenDaySonnet, seconds: 7 * 86_400)].compactMap { $0 })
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
    private struct GeminiLimit: Decodable { let percent: Double; let reset: String? }
    private struct GeminiPage: Decodable { let current: GeminiLimit?; let weekly: GeminiLimit? }

    /// Reads the text of gemini.google.com/usage: "Current usage" (outer ring) and "Weekly limit" (inner ring).
    static func gemini(_ data: Data, now: Date = .now) throws -> UsageSnapshot {
        guard let page = try? JSONDecoder().decode(GeminiPage.self, from: data),
              page.current != nil || page.weekly != nil else { throw UsageError.unexpected }
        func row(_ title: String, _ limit: GeminiLimit?) -> LimitRow? {
            limit.map { LimitRow(title: title, percent: $0.percent, resetsAt: $0.reset.flatMap { geminiResetDate($0, now: now) }) }
        }
        return UsageSnapshot(short: row("Current usage", page.current), long: row("Weekly limit", page.weekly))
    }

    /// Parses "at 11:50 PM" (next occurrence) or "Nov 3 at 10:50 AM" (next occurrence, this or next year).
    static func geminiResetDate(_ text: String, now: Date = .now, calendar: Calendar = .current) -> Date? {
        var s = text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespaces)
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
            c.year = calendar.component(.year, from: now)
            guard let date = calendar.date(from: c) else { return nil }
            if date < now.addingTimeInterval(-86_400) { c.year! += 1; return calendar.date(from: c) }
            return date
        }
        return nil
    }
}
