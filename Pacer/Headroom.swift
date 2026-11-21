import Foundation

/// Headroom Router logic: how much of each account's current limit will still be free when it resets,
/// and which account to use right now. Pure data in, pure data out, so it can be tested without any UI.
enum Headroom {
    /// What the router needs to know about one account.
    struct Candidate {
        let account: Account
        let usage: UsageSnapshot?
        let signedOut: Bool
    }

    /// One ranked account.
    struct Entry: Identifiable {
        let account: Account
        /// The limit the figure is based on: whichever of the account's limits has the least room left.
        let row: LimitRow
        /// 0 to 100: how much of the limit is projected to be unused at reset.
        let headroom: Double
        /// The limit is used up right now (a limit whose reset time has passed counts as reset).
        let locked: Bool
        var id: UUID { account.id }

        var label: String { account.label }
        /// Whole percent shown in the UI.
        var freePercent: Int { Int(headroom.rounded()) }
        /// Nothing (to the nearest percent) will be left at reset.
        var isTight: Bool { freePercent <= 0 }
        /// The limit is already used up right now.
        var isLockedNow: Bool { locked }
        var resetsAt: Date? { row.resetsAt }
        /// "5-hour limit", "weekly limit", ...
        var windowName: String { Headroom.windowName(for: row) }
    }

    /// The router's answer for a set of accounts.
    struct Result {
        /// Best first. Ties go to the account that resets sooner.
        let ranked: [Entry]
        var best: Entry? { ranked.first }
        /// Every account is projected to run out (or already has).
        var everythingTight: Bool { ranked.allSatisfy(\.isTight) }
    }

    /// The limit used for an account: the tighter of its short and long limits (the one with less room left at its
    /// reset), so an account that is full for the week isn't recommended because its 5-hour limit is empty.
    /// `history` is the store's samples, used to measure the recent rate; without it the window average is used.
    static func row(for usage: UsageSnapshot, account: UUID? = nil, now: Date, history: [HistorySample] = []) -> LimitRow? {
        pick(for: usage, account: account, now: now, history: history)?.row
    }

    /// The tighter limit with its headroom.
    static func pick(for usage: UsageSnapshot, account: UUID?, now: Date, history: [HistorySample])
        -> (row: LimitRow, headroom: Double)? {
        var best: (row: LimitRow, headroom: Double)?
        for (row, isLong) in [(usage.short, false), (usage.long, true)] {
            guard let row else { continue }
            let free = headroom(for: row, now: now, history: history, account: account, long: isLong)
            if best == nil || free < best!.headroom { best = (row, free) }
        }
        return best
    }

    /// 100 minus the projected percent at reset, clamped to 0...100. Too early in a window (or before it starts),
    /// when no projection is possible, it is 100 minus the current percent. A limit whose reset has passed is empty.
    static func headroom(for row: LimitRow, now: Date, history: [HistorySample] = [], account: UUID? = nil,
                         long: Bool = false) -> Double {
        let current = min(max(row.effectivePercent(now: now), 0), 100)
        guard !row.hasReset(now: now) else { return 100 }
        let recent = account.map { PaceResult.samples(from: history, account: $0, long: long, now: now) } ?? []
        guard let pace = PaceResult.evaluate(row, now: now, recent: recent), let rate = pace.ratePerSecond else {
            return 100 - current
        }
        let secondsLeft = max(0, pace.resetsAt.timeIntervalSince(now))
        let projected = min(100, current + rate * secondsLeft)
        return max(0, 100 - projected)
    }

    /// "5-hour limit", "weekly limit", or a lowercased version of the row's own title.
    static func windowName(for row: LimitRow) -> String {
        if let phrase = row.phrase { return phrase }
        guard let seconds = row.windowSeconds else { return row.title.lowercased() }
        if seconds == 5 * 3600 { return "5-hour limit" }
        if seconds == 7 * 86_400 { return "weekly limit" }
        if seconds < 86_400 { return "\(Int((seconds / 3600).rounded()))-hour limit" }
        return "\(Int((seconds / 86_400).rounded()))-day limit"
    }

    /// Ranks every account that has usage (signed-out accounts and accounts with no limits are skipped).
    static func rank(_ candidates: [Candidate], now: Date, history: [HistorySample] = []) -> Result {
        let entries: [Entry] = candidates.compactMap { candidate in
            guard !candidate.signedOut, let usage = candidate.usage,
                  let pick = pick(for: usage, account: candidate.account.id, now: now, history: history) else { return nil }
            return Entry(account: candidate.account, row: pick.row, headroom: pick.headroom,
                         locked: pick.row.effectivePercent(now: now) >= 100)
        }
        let ranked = entries.sorted { a, b in
            if a.freePercent != b.freePercent { return a.freePercent > b.freePercent }
            switch (a.resetsAt, b.resetsAt) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            default: return false
            }
        }
        return Result(ranked: ranked)
    }

    /// The page to open for an account when it is not read from the Gemini Mac app.
    static func webURL(for provider: Provider) -> URL {
        switch provider {
        case .claude: URL(string: "https://claude.ai")!
        case .chatgpt: URL(string: "https://chatgpt.com")!
        case .gemini: URL(string: "https://gemini.google.com")!
        case .geminiChat: URL(string: "https://gemini.google.com/app")!
        }
    }
}
