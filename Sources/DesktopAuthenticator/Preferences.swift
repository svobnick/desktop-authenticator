import Foundation

@MainActor
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var shortcut: Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") }
    }

    /// Take a copied code out of the clipboard after half a minute.
    @Published var clearsClipboard: Bool {
        didSet { defaults.set(clearsClipboard, forKey: "clearsClipboard") }
    }

    /// Ask for Touch ID (or the login password) the first time the list opens after the Mac locks.
    @Published var requiresTouchID: Bool {
        didSet { defaults.set(requiresTouchID, forKey: "requiresTouchID") }
    }

    init() {
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
        clearsClipboard = defaults.object(forKey: "clearsClipboard") as? Bool ?? true
        requiresTouchID = defaults.object(forKey: "requiresTouchID") as? Bool ?? true
    }

    var clipboardLifetime: Double? { clearsClipboard ? 30 : nil }
}
