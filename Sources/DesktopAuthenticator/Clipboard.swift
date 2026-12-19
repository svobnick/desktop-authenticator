import AppKit

enum Clipboard {
    /// Clipboard managers that follow nspasteboard.org leave such items out of their history.
    private static let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    /// Puts a code in the clipboard and, after `clearAfter` seconds, takes it out again
    /// unless something else was copied since.
    static func copy(_ text: String, clearAfter seconds: Double?) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        board.setString(text, forType: concealed)
        guard let seconds else { return }
        let count = board.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if board.changeCount == count { board.clearContents() }
        }
    }
}
