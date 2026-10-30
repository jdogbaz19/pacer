import Foundation

/// What the app shares with the desktop widget through the App Group container.
struct WidgetLimit: Codable, Equatable {
    var title: String
    var percent: Double
    var resetsAt: Date?
}

struct WidgetAccount: Codable, Equatable, Identifiable {
    var id: UUID
    var label: String
    var short: WidgetLimit?
    var long: WidgetLimit?
    var signedOut: Bool
    var palette: RingPalette?
}

struct WidgetPayload: Codable, Equatable {
    var accounts: [WidgetAccount]
    var updated: Date
}

enum WidgetShare {
    static let groupID = "KK8UJ36QK9.group.com.joshbrawley.pacer"
    static let kind = "PacerWidget"

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appendingPathComponent("usage.json")
    }

    static func write(_ payload: WidgetPayload) {
        guard let url = fileURL else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        try? encoder.encode(payload).write(to: url, options: .atomic)
    }

    static func read() -> WidgetPayload? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetPayload.self, from: data)
    }
}
