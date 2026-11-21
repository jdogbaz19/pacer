import Foundation

struct AlertSettings: Codable, Equatable {
    var thresholds: [Int] = [80, 95]
    var notifyOnReset = true
    var shortOnly = false

    static let key = "pacer.alertSettings", perProviderKey = "pacer.alertSettingsByProvider"

    /// Settings per service. Anyone who set alerts before this was per service keeps them for every service.
    static func loadAll() -> [String: AlertSettings] {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: perProviderKey),
           let all = try? JSONDecoder().decode([String: AlertSettings].self, from: data) { return all }
        guard let data = defaults.data(forKey: key), let old = try? JSONDecoder().decode(AlertSettings.self, from: data)
        else { return [:] }
        return Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0.rawValue, old) })
    }

    static func saveAll(_ all: [String: AlertSettings]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: perProviderKey)
    }
}

struct PacerAlert: Equatable {
    let id: String
    let title: String
    let body: String
}

enum AlertEngine {
    /// Reset times are grouped into 15-minute buckets in the de-duplication keys, and the neighbouring buckets count
    /// as the same window. Some services only say "resets in 3h 28m", so the same reset is worked out a little
    /// differently on every check.
    private static let bucketSeconds = 900.0

    /// Alerts to send for a fresh reading. Threshold alerts fire once per window for the highest threshold
    /// crossed; a "fresh again" alert fires when a heavily used limit drops back down.
    ///
    /// `notified` holds keys shaped `<base>|<epoch>`: the base says what was alerted, the epoch when (for pruning).
    static func alerts(label: String, accountID: UUID, previous: UsageSnapshot?, current: UsageSnapshot,
                       settings: AlertSettings, now: Date, notified: inout Set<String>) -> [PacerAlert] {
        var result: [PacerAlert] = []
        let rows = settings.shortOnly ? [current.short].compactMap { $0 } : [current.short, current.long].compactMap { $0 }
        let stamp = Int(now.timeIntervalSince1970)

        for row in rows {
            // A limit with no reset time has one open-ended window; its keys are cleared once usage falls well back.
            let bucket = row.resetsAt.map { Int(($0.timeIntervalSince1970 / bucketSeconds).rounded()) }
            let prefix = "\(accountID)|\(row.title)|"
            if bucket == nil, let lowest = settings.thresholds.min(), row.percent < Double(lowest) - 10 {
                notified = notified.filter { !$0.hasPrefix(prefix + "none|") }
            }
            func base(_ threshold: Int, _ b: Int?) -> String { prefix + (b.map(String.init) ?? "none") + "|\(threshold)" }
            let crossed = settings.thresholds.sorted().filter { row.percent >= Double($0) }
            if let top = crossed.last {
                let neighbours = (bucket.map { [$0 - 1, $0, $0 + 1] } ?? [nil]).map { base(top, $0) }
                if !has(notified, neighbours) {
                    for threshold in crossed { notified.insert(base(threshold, bucket) + "|\(stamp)") }
                    var body = ""
                    if let resetsAt = row.resetsAt { body = "Resets \(resetsAt.formatted(.relative(presentation: .named, unitsStyle: .wide)))." }
                    result.append(PacerAlert(id: base(top, bucket), title: "\(label) \(row.title.lowercased()) at \(Int(row.percent))%", body: body))
                }
            }
            if settings.notifyOnReset,
               let before = [previous?.short, previous?.long].compactMap({ $0 }).first(where: { $0.title == row.title }),
               before.percent >= 50, row.percent <= before.percent - 40 {
                let key = "reset|\(accountID)|\(row.title)|\(Int(now.timeIntervalSince1970 / 3600))"
                if !has(notified, [key]) {
                    notified.insert(key + "|\(stamp)")
                    result.append(PacerAlert(id: key, title: "\(label) is fresh again",
                                             body: "Your \(row.title.lowercased()) just reset and is at \(Int(row.percent))%."))
                }
            }
        }
        // Keep the de-duplication set from growing forever: drop the oldest keys, not the alphabetically first.
        // (Keys from older builds have no time and go first.)
        if notified.count > 400 {
            func age(_ key: String) -> Int { key.split(separator: "|").last.flatMap { Int($0) } ?? 0 }
            notified = Set(notified.sorted { age($0) > age($1) }.prefix(300))
        }
        return result
    }

    /// True when a stored key starts with one of the bases (a base ends where its `|<epoch>` begins).
    private static func has(_ notified: Set<String>, _ bases: [String]) -> Bool {
        notified.contains { key in bases.contains { key.hasPrefix($0 + "|") } }
    }
}

enum RingPaletteStorage {
    static let key = "pacer.ringPalettes"

    static func load() -> [String: RingPalette] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String: RingPalette].self, from: $0) } ?? [:]
    }

    static func save(_ palettes: [String: RingPalette]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(palettes), forKey: key)
    }
}
