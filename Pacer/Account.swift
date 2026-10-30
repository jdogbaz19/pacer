import Foundation

/// One signed-in account. `storeID == nil` uses the app's default web storage; extra accounts get their own
/// isolated storage so two accounts of the same service can be signed in at once.
struct Account: Codable, Identifiable, Equatable {
    var id = UUID()
    var provider: Provider
    var name: String
    var storeID: UUID?

    var label: String { name.isEmpty ? provider.rawValue : "\(provider.rawValue) · \(name)" }
}

enum AccountStorage {
    static let accountsKey = "pacer.accounts", selectedKey = "pacer.selected"

    static func load() -> [Account] {
        guard let data = UserDefaults.standard.data(forKey: accountsKey),
              let accounts = try? JSONDecoder().decode([Account].self, from: data), !accounts.isEmpty
        else { return [Account(provider: .claude, name: "")] }
        return accounts
    }

    static func save(_ accounts: [Account]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(accounts), forKey: accountsKey)
    }
}
