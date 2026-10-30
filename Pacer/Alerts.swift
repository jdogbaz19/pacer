import Foundation

struct AlertSettings: Codable, Equatable {
    var thresholds: [Int] = [80, 95]
    var notifyOnReset = true
    var quietEnabled = false
    var quietStartHour = 22
    var quietEndHour = 7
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
    static func isQuiet(_ settings: AlertSettings, now: Date, calendar: Calendar = .current) -> Bool {
        guard settings.quietEnabled, settings.quietStartHour != settings.quietEndHour else { return false }
        let hour = calendar.component(.hour, from: now)
        let (start, end) = (settings.quietStartHour, settings.quietEndHour)
        return start < end ? (hour >= start && hour < end) : (hour >= start || hour < end)
    }

    /// Alerts to send for a fresh reading. Threshold alerts fire once per window for the highest threshold
    /// crossed; a "fresh again" alert fires when a heavily used limit drops back down. Nothing is recorded
    /// as sent during quiet hours, so a still-high limit alerts once they end.
    static func alerts(label: String, accountID: UUID, previous: UsageSnapshot?, current: UsageSnapshot,
                       settings: AlertSettings, now: Date, notified: inout Set<String>,
                       calendar: Calendar = .current) -> [PacerAlert] {
        guard !isQuiet(settings, now: now, calendar: calendar) else { return [] }
        var result: [PacerAlert] = []
        let rows = settings.shortOnly ? [current.short].compactMap { $0 } : [current.short, current.long].compactMap { $0 }

        for row in rows {
            let reset = Int(row.resetsAt?.timeIntervalSince1970 ?? 0)
            let crossed = settings.thresholds.sorted().filter { row.percent >= Double($0) }
            if let top = crossed.last {
                let keys = crossed.map { "\(accountID)-\(row.title)-\(reset)-\($0)" }
                if !notified.contains(keys.last!) {
                    keys.forEach { notified.insert($0) }
                    var body = ""
                    if let resetsAt = row.resetsAt { body = "Resets \(resetsAt.formatted(.relative(presentation: .named, unitsStyle: .wide)))." }
                    result.append(PacerAlert(id: keys.last!, title: "\(label) \(row.title.lowercased()) at \(Int(row.percent))%", body: body))
                    _ = top
                }
            }
            if settings.notifyOnReset,
               let before = [previous?.short, previous?.long].compactMap({ $0 }).first(where: { $0.title == row.title }),
               before.percent >= 50, row.percent <= before.percent - 40 {
                let key = "reset-\(accountID)-\(row.title)-\(Int(now.timeIntervalSince1970 / 3600))"
                if notified.insert(key).inserted {
                    result.append(PacerAlert(id: key, title: "\(label) is fresh again",
                                             body: "Your \(row.title.lowercased()) just reset and is at \(Int(row.percent))%."))
                }
            }
        }
        // Keep the de-duplication set from growing forever.
        if notified.count > 80 { notified = Set(notified.sorted().suffix(60)) }
        return result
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
