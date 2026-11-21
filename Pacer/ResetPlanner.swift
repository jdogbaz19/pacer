import Foundation

/// Plans the next 24 hours across accounts: for each one, when it is in use, when the current pace would lock it out,
/// and when fresh quota arrives. Pure logic (no SwiftUI), so it can be checked with sample data.
struct ResetPlanner {
    /// How far ahead the plan looks.
    static let horizon: TimeInterval = 24 * 3600
    /// How long the highlighted "best window" for a big task is.
    static let bestWindowLength: TimeInterval = 3 * 3600
    /// An account with less headroom than this (percent) counts as busy when picking the reset to wait for.
    static let busyHeadroom: Double = 50

    enum SegmentKind: Equatable { case inUse, lockedOut, fresh }

    struct Segment: Equatable {
        let kind: SegmentKind
        let start: Date
        let end: Date
    }

    /// One span where an account can't be used: from when it hits 100% (or now) until its limit resets.
    struct Lockout: Equatable {
        let start: Date
        /// When the limit resets, even if that is beyond the 24 hour horizon.
        let resumes: Date
        var isActive: Bool
        /// Which limit causes it: "5-hour limit", "weekly limit", ...
        var limitName: String
    }

    /// One signed-in account with usage, as the planner sees it.
    struct Input {
        let id: UUID
        let label: String
        let provider: Provider
        let usage: UsageSnapshot
    }

    struct Lane: Identifiable {
        let id: UUID
        let label: String
        let provider: Provider
        /// Percent of quota still free right now (the tighter of the short and weekly limits), 0 to 100.
        let headroom: Double
        /// Covers now through now + 24 hours with no gaps, in time order.
        let segments: [Segment]
        let lockouts: [Lockout]
        /// When the account is usable again for the rest of the day, if it is busy or locked out now and that happens
        /// within 24 hours. Nil when it is already fresh, or never frees up inside the window.
        let freshAt: Date?
        var isLockedNow: Bool { lockouts.contains { $0.isActive } }
    }

    struct BestWindow: Equatable {
        let laneID: UUID
        let label: String
        let start: Date
        let end: Date
    }

    struct HeadsUp: Identifiable {
        enum Kind { case lockedNow, projected }
        let kind: Kind
        let laneID: UUID
        let label: String
        /// When the lockout starts (now, for one that has already begun).
        let start: Date
        /// When the limit resets and the account comes back.
        let resumes: Date
        /// Which limit causes it: "5-hour limit", "weekly limit", ...
        let limitName: String
        var id: String { "\(laneID.uuidString)|\(start.timeIntervalSince1970)" }
    }

    let now: Date
    let lanes: [Lane]
    /// The account with the most headroom right now, if any account has some.
    let workNow: Lane?
    /// A window for a long task, right after the soonest-resetting busy account resets.
    let bestWindow: BestWindow?
    /// Lockouts: ones in progress first, then upcoming ones by start time.
    let headsUp: [HeadsUp]

    var isEmpty: Bool { lanes.isEmpty }
    var end: Date { now.addingTimeInterval(Self.horizon) }

    /// An account about to lock out within this long isn't the one to start work on.
    static let soonLockout: TimeInterval = 3 * 3600

    /// `history` is the store's samples, used to measure each limit's recent rate; without it the window average is used.
    init(inputs: [Input], now: Date, history: [HistorySample] = []) {
        self.now = now
        let end = now.addingTimeInterval(Self.horizon)
        let lanes = inputs.compactMap { Self.lane(for: $0, now: now, end: end, history: history) }
        self.lanes = lanes

        // Most room first, skipping accounts on course to lock out soon. If every one is, take the one that lasts longest.
        let open = lanes.filter { !$0.isLockedNow && $0.headroom > 0 }
        let steady = open.filter { lane in
            !lane.lockouts.contains { $0.start < now.addingTimeInterval(Self.soonLockout) }
        }
        if !steady.isEmpty {
            workNow = steady.max { $0.headroom < $1.headroom }
        } else {
            workNow = open.max { a, b in
                (a.lockouts.first?.start ?? .distantFuture) < (b.lockouts.first?.start ?? .distantFuture)
            }
        }

        let busy = lanes.filter { $0.freshAt != nil && ($0.headroom < Self.busyHeadroom || !$0.lockouts.isEmpty) }
        if let soonest = busy.min(by: { ($0.freshAt ?? .distantFuture) < ($1.freshAt ?? .distantFuture) }),
           let start = soonest.freshAt {
            bestWindow = BestWindow(laneID: soonest.id, label: soonest.label, start: start,
                                    end: min(start.addingTimeInterval(Self.bestWindowLength), end))
        } else {
            bestWindow = nil
        }

        headsUp = lanes.flatMap { lane in
            lane.lockouts.map { HeadsUp(kind: $0.isActive ? .lockedNow : .projected, laneID: lane.id,
                                        label: lane.label, start: $0.start, resumes: $0.resumes,
                                        limitName: $0.limitName) }
        }.sorted { a, b in
            if (a.kind == .lockedNow) != (b.kind == .lockedNow) { return a.kind == .lockedNow }
            return a.start < b.start
        }
    }

    func lane(_ id: UUID) -> Lane? { lanes.first { $0.id == id } }

    /// Where `date` falls across the 24 hour timeline, 0 (now) to 1 (24 hours out).
    func fraction(of date: Date) -> Double {
        min(1, max(0, date.timeIntervalSince(now) / Self.horizon))
    }

    // MARK: Building a lane

    private static func lane(for input: Input, now: Date, end: Date, history: [HistorySample]) -> Lane? {
        let usage = input.usage
        guard usage.short != nil || usage.long != nil else { return nil }
        // A limit whose reset time has already passed has started over, so it no longer counts.
        let live = [usage.short, usage.long].enumerated().compactMap { index, row in
            row.map { (row: $0, isLong: index == 1) }
        }.filter { ($0.row.resetsAt ?? .distantFuture) > now }

        // Spans where an account is (or is projected to be) at 100% until a limit resets.
        var spans: [(start: Date, resumes: Date, name: String)] = []
        for (row, isLong) in live {
            guard let reset = row.resetsAt else { continue }
            let name = Headroom.windowName(for: row)
            if row.percent >= 100 {
                spans.append((now, reset, name))
            } else if let pace = PaceResult.evaluate(row, now: now, history: history, account: input.id, long: isLong),
                      pace.runsOutBeforeReset, let hit = pace.projectedHit {
                spans.append((max(hit, now), reset, name))
            }
        }
        spans = spans.filter { $0.start < $0.resumes && $0.start < end }.sorted { $0.start < $1.start }
        var merged: [(start: Date, resumes: Date, name: String)] = []
        for span in spans {
            if let last = merged.last, span.start <= last.resumes {
                merged[merged.count - 1].resumes = max(last.resumes, span.resumes)
            } else {
                merged.append(span)
            }
        }
        let lockouts = merged.map { Lockout(start: $0.start, resumes: $0.resumes, isActive: $0.start <= now, limitName: $0.name) }

        // The first live limit (short, else weekly) sets how long the account counts as "in use".
        var inUseUntil: Date?
        if let primary = live.first?.row, primary.percent > 0 { inUseUntil = primary.resetsAt }

        // Cut the 24 hours at every change, then label each piece.
        var cuts: Set<Date> = [now, end]
        for lock in lockouts { cuts.insert(min(max(lock.start, now), end)); cuts.insert(min(lock.resumes, end)) }
        if let inUseUntil, inUseUntil < end { cuts.insert(inUseUntil) }
        let points = cuts.sorted()

        var segments: [Segment] = []
        for (a, b) in zip(points, points.dropFirst()) where b > a {
            let mid = a.addingTimeInterval(b.timeIntervalSince(a) / 2)
            let kind: SegmentKind
            if lockouts.contains(where: { $0.start <= mid && mid < $0.resumes }) {
                kind = .lockedOut
            } else if let inUseUntil, mid < inUseUntil {
                kind = .inUse
            } else {
                kind = .fresh
            }
            if let last = segments.last, last.kind == kind {
                segments[segments.count - 1] = Segment(kind: kind, start: last.start, end: b)
            } else {
                segments.append(Segment(kind: kind, start: a, end: b))
            }
        }

        var freshAt: Date?
        if segments.count > 1, let last = segments.last, last.kind == .fresh { freshAt = last.start }

        let used = live.map(\.row.percent).max() ?? 0
        let headroom = lockouts.contains { $0.isActive } ? 0 : min(100, max(0, 100 - used))
        return Lane(id: input.id, label: input.label, provider: input.provider, headroom: headroom,
                    segments: segments, lockouts: lockouts, freshAt: freshAt)
    }
}
