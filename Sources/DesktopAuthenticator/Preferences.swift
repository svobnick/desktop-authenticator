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

    init() {
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
        clearsClipboard = defaults.object(forKey: "clearsClipboard") as? Bool ?? true
    }

    var clipboardLifetime: Double? { clearsClipboard ? 30 : nil }
}
