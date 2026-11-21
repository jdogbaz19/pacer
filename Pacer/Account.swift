import Foundation

/// One signed-in account. `storeID == nil` uses the app's default web storage; extra accounts get their own
/// isolated storage so two accounts of the same service can be signed in at once.
struct Account: Codable, Identifiable, Equatable {
    var id = UUID()
    var provider: Provider
    var name: String
    var storeID: UUID?
    /// Gemini only: which model group drives the rings. Nil means the first one.
    var geminiGroup: String?
    /// Claude only: which limits the outer and inner rings show. Nil means 5-hour outside, weekly inside.
    var rings: RingChoice?

    /// What the account is called everywhere: its nickname (e.g. "Claude Work"), or the service name if none is set.
    var label: String {
        let nickname = name.trimmingCharacters(in: .whitespaces)
        return nickname.isEmpty ? provider.rawValue : nickname
    }
}

enum AccountStorage {
    static let accountsKey = "pacer.accounts", selectedKey = "pacer.selected"

    static func load() -> [Account] {
        guard let data = UserDefaults.standard.data(forKey: accountsKey),
              let accounts = try? JSONDecoder().decode([Lossy].self, from: data) else { return [] }
        return accounts.compactMap(\.account)
    }

    /// Decodes one saved account, or nil when it belongs to a service Pacer no longer has (so the others still load).
    private struct Lossy: Decodable {
        let account: Account?
        init(from decoder: Decoder) throws { account = try? Account(from: decoder) }
    }

    /// Saves the accounts. Entries this build can't decode (a service added by a newer build) are written back as they
    /// were, so going back to an older build and forward again doesn't lose them. `keepUnknown: false` drops them too
    /// (for "Delete my data").
    static func save(_ accounts: [Account], keepUnknown: Bool = true) {
        let defaults = UserDefaults.standard
        var entries: [Any] = []
        if let data = try? JSONEncoder().encode(accounts), let array = (try? JSONSerialization.jsonObject(with: data)) as? [Any] {
            entries = array
        }
        if keepUnknown, let old = defaults.data(forKey: accountsKey),
           let array = (try? JSONSerialization.jsonObject(with: old)) as? [Any] {
            for item in array where item is [String: Any] {
                guard let data = try? JSONSerialization.data(withJSONObject: item) else { continue }
                if (try? JSONDecoder().decode(Account.self, from: data)) == nil { entries.append(item) }
            }
        }
        defaults.set(try? JSONSerialization.data(withJSONObject: entries), forKey: accountsKey)
    }
}
