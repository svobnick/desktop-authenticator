import AuthenticatorCore
import Foundation

@MainActor
final class AccountStore: ObservableObject {
    /// Sorted by title, the order the popover lists them in.
    @Published private(set) var accounts: [Account] = []
    @Published private(set) var loadError: String?

    private let keychain = KeychainStore(service: "com.svobnick.DesktopAuthenticator", account: "accounts")
    /// False after a failed read: saving then would overwrite accounts we could not see.
    private var canSave = false

    /// With `demo`, made-up accounts that live in memory only: the Keychain is never touched.
    private let demo: Bool

    /// Whether the accounts are read into memory. They are read on first use, not at launch, and
    /// dropped again when the Mac locks, so Touch ID can stand in front of them.
    @Published private(set) var isUnlocked = false
    /// Told about every saved change, so the backup can follow it.
    var onSave: (([Account]) -> Void)?

    init(demo: Bool = false) {
        self.demo = demo
        if demo { load() }
    }

    /// Reads the accounts from the Keychain, if they are not in memory yet.
    func unlock() {
        if !isUnlocked { load() }
    }

    /// Forgets the accounts until the next unlock.
    func lock() {
        guard !demo else { return }
        accounts = []
        canSave = false
        isUnlocked = false
    }

    func load() {
        if demo {
            let secret = Data("12345678901234567890".utf8)
            accounts = sorted([
                Account(issuer: "GitHub", name: "octocat", secret: secret),
                Account(issuer: "Google", name: "someone@gmail.com", secret: secret + Data([1])),
                Account(issuer: "AWS", name: "root", secret: secret + Data([2]), digits: 8),
                Account(issuer: "Slack", name: "work", secret: secret + Data([3])),
                Account(issuer: "", name: "vpn.example.com", secret: secret + Data([4])),
            ])
            canSave = true
            isUnlocked = true
            return
        }
        do {
            if let data = try keychain.read() {
                accounts = sorted(try JSONDecoder().decode([Account].self, from: data))
            }
            loadError = nil
            canSave = true
            isUnlocked = true
        } catch {
            loadError = error.localizedDescription
            canSave = false
        }
    }

    /// Adds the accounts not stored yet (same secret, same name) and says how many were new.
    @discardableResult
    func add(_ new: [Account]) throws -> Int {
        var added = 0
        var next = accounts
        for account in new where !next.contains(where: { $0.secret == account.secret && $0.name == account.name }) {
            next.append(account)
            added += 1
        }
        if added > 0 { try save(next) }
        return added
    }

    func rename(_ account: Account, issuer: String, name: String) throws {
        var next = accounts
        guard let index = next.firstIndex(where: { $0.id == account.id }) else { return }
        next[index].issuer = issuer
        next[index].name = name
        try save(next)
    }

    func delete(_ account: Account) throws {
        try save(accounts.filter { $0.id != account.id })
    }

    private func save(_ next: [Account]) throws {
        guard canSave else {
            throw NSError(domain: "AccountStore", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The stored accounts could not be read, so nothing is saved. \(loadError ?? "")",
            ])
        }
        if !demo { try keychain.write(try JSONEncoder().encode(next)) }
        accounts = sorted(next)
        if !demo { onSave?(next) }
    }

    private func sorted(_ list: [Account]) -> [Account] {
        list.sorted {
            let order = $0.title.localizedCaseInsensitiveCompare($1.title)
            return order == .orderedSame
                ? $0.subtitle.localizedCaseInsensitiveCompare($1.subtitle) == .orderedAscending
                : order == .orderedAscending
        }
    }
}
