import AuthenticatorCore
import SwiftUI

/// Adds accounts from a pasted link or a setup key typed by hand.
struct AddAccountView: View {
    @ObservedObject var store: AccountStore
    let close: () -> Void

    @State private var text = ""
    @State private var issuer = ""
    @State private var name = ""
    @State private var status: Status?

    enum Status {
        case done(String)
        case failed(String)
    }

    private var isLink: Bool { text.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("otpauth") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Account").font(.title2.bold())

            VStack(alignment: .leading, spacing: 6) {
                Text("Paste an otpauth:// link, a Google Authenticator export link, or a setup key.")
                    .foregroundStyle(.secondary)
                TextField("otpauth://… or JBSW Y3DP EHPK 3PXP", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit(addFromText)
                if !isLink && !text.isEmpty {
                    HStack {
                        TextField("Service (e.g. GitHub)", text: $issuer)
                        TextField("Account (e.g. me@mail.com)", text: $name)
                    }
                    .textFieldStyle(.roundedBorder)
                }
            }

            extraSources

            if let status {
                switch status {
                case .done(let message): Label(message, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let message): Label(message, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                }
            }

            HStack {
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
                Button("Add", action: addFromText)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    @ViewBuilder private var extraSources: some View {
        EmptyView()
    }

    private func addFromText() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            if isLink {
                try add(LinkImporter.read(trimmed))
            } else {
                try add(ImportResult(accounts: [LinkImporter.account(secret: trimmed, issuer: issuer, name: name)]))
            }
            text = ""; issuer = ""; name = ""
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    /// Stores what a link or code gave and says what happened.
    func add(_ result: ImportResult) throws {
        let added = try store.add(result.accounts)
        var parts = [added == 1 ? "Added 1 account" : "Added \(added) accounts"]
        let duplicates = result.accounts.count - added
        if duplicates > 0 { parts.append("\(duplicates) already here") }
        if result.skipped > 0 { parts.append("\(result.skipped) HOTP skipped") }
        if result.batchSize > 1 { parts.append("code \(result.batchIndex + 1) of \(result.batchSize)") }
        status = .done(parts.joined(separator: ", "))
    }
}
