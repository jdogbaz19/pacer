import Foundation

/// One signed-in account. `storeID == nil` uses the app's default web storage; extra accounts get their own
/// isolated storage so two accounts of the same service can be signed in at once.
struct Account: Codable, Identifiable, Equatable {
    var id = UUID()
    var provider: Provider
    var name: String
    var storeID: UUID?
    /// Gemini only: which model group of the usage page to show. Nil means the first one.
    var geminiGroup: String?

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
              let accounts = try? JSONDecoder().decode([Account].self, from: data) else { return [] }
        return accounts
    }

    static func save(_ accounts: [Account]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(accounts), forKey: accountsKey)
    }
}
