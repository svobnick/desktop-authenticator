import AppKit
import SwiftUI

/// The backup part of Settings: set a password and a folder once, then it follows every change.
struct BackupSettingsSection: View {
    @ObservedObject var backup: BackupController
    /// Turns backup on with the accounts in hand (after Touch ID if needed); returns an error text.
    let turnOn: (URL, String, @escaping (String?) -> Void) -> Void
    let backUpNow: () -> Void

    @State private var folder = BackupController.suggestedFolder().url
    @State private var password = ""
    @State private var repeated = ""
    @State private var error: String?

    private var passwordProblem: String? {
        if password.count < 8 { return "At least 8 characters" }
        if password != repeated { return "The passwords differ" }
        return nil
    }

    var body: some View {
        Section {
            if let current = backup.folder {
                LabeledContent("Backing up to") {
                    Button(BackupController.displayName(of: current)) {
                        NSWorkspace.shared.activateFileViewerSelecting([backup.fileURL ?? current])
                    }
                    .buttonStyle(.link)
                    .help("Show in Finder")
                }
                LabeledContent("Last backup") {
                    if let failure = backup.lastError {
                        Text(failure).foregroundStyle(.red)
                    } else if let date = backup.lastBackup {
                        Text(date, format: .relative(presentation: .named))
                    } else {
                        Text("Not yet").foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Spacer()
                    Button("Turn Off") { backup.turnOff() }
                    Button("Back Up Now", action: backUpNow)
                }
            } else {
                LabeledContent("Folder") {
                    HStack(spacing: 8) {
                        Text(BackupController.displayName(of: folder))
                            .lineLimit(1).truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choose…", action: chooseFolder)
                    }
                }
                SecureField("Backup password", text: $password)
                SecureField("Repeat password", text: $repeated)
                HStack(alignment: .firstTextBaseline) {
                    Text(error ?? (password.isEmpty ? "The backup can only be opened with this password, keep it somewhere safe" : passwordProblem ?? "Ready"))
                        .font(.callout)
                        .foregroundStyle(error == nil ? Color.secondary : Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Turn On Backup") {
                        turnOn(folder, password) { problem in
                            error = problem
                            if problem == nil { password = ""; repeated = "" }
                        }
                    }
                    .disabled(passwordProblem != nil)
                }
            }
        } header: {
            Text("Encrypted backup")
        } footer: {
            Text("A copy sealed with your password is saved after every change. In a Google Drive folder it reaches the cloud through Drive for desktop.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder.deletingLastPathComponent()
        panel.prompt = "Choose"
        if panel.runModal() == .OK, let url = panel.url { folder = url }
    }
}
