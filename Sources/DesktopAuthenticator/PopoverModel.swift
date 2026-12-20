import AuthenticatorCore
import Foundation

/// What the popover's keyboard moves: the search text and the highlighted row.
@MainActor
final class PopoverModel: ObservableObject {
    @Published var query = "" {
        didSet { if query != oldValue { selection = 0 } }
    }
    @Published var selection = 0
    /// The row whose code was just copied: it shows "Copied" for a moment before the popover closes.
    @Published var copiedID: UUID?
    /// While ⌘ is held every one of the first nine rows shows its ⌘1…⌘9 keycap.
    @Published var commandHeld = false
    /// Bumped on every opening, so the view puts the cursor back into the search field.
    @Published private(set) var openings = 0

    func reset() {
        query = ""
        selection = 0
        copiedID = nil
        commandHeld = false
        openings += 1
    }

    /// Accounts whose service or name contain the query; those that start with it come first.
    func matches(in accounts: [Account]) -> [Account] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return accounts }
        let found = accounts.filter {
            $0.title.localizedCaseInsensitiveContains(needle) || $0.subtitle.localizedCaseInsensitiveContains(needle)
        }
        let starts = found.filter { $0.title.lowercased().hasPrefix(needle.lowercased()) }
        return starts + found.filter { !$0.title.lowercased().hasPrefix(needle.lowercased()) }
    }

    func move(_ step: Int, count: Int) {
        guard count > 0 else { return }
        selection = min(max(selection + step, 0), count - 1)
    }
}
