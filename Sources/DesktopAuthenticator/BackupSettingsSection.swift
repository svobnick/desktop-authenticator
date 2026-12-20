import AuthenticatorCore
import AppKit
import SwiftUI

/// The backup part of Settings. Off until the person sets it up: no folder is looked at and
/// nothing is asked for before they choose to.
struct BackupSettingsSection: View {
    @ObservedObject var backup: BackupController
    /// Turns backup on with the accounts in hand (after Touch ID if needed); returns an error text.
    let turnOn: (URL, String, @escaping (String?) -> Void) -> Void
    let backUpNow: () -> Void

    @State private var settingUp = false
    @State private var folder: URL?
    @State private var password = ""
    @State private var repeated = ""
    @State private var error: String?

    /// What still stands between the form and turning backup on.
    private var missing: String? {
        if folder == nil { return "Choose a folder" }
        if password.count < Backup.minimumPasswordLength {
            return "Password: at least \(Backup.minimumPasswordLength) characters"
        }
        if password != repeated { return "The passwords differ" }
        return nil
    }

    var body: some View {
        Section("Backup") {
            if let current = backup.folder {
                on(current)
            } else if settingUp {
                setUp
            } else {
                off
            }
        }
    }

    private var off: some View {
        Group {
            LabeledContent {
                Button("Set Up…") { settingUp = true }
            } label: {
                Text("Encrypted backup")
                Text("Off")
            }
            note("Keeps an encrypted copy of your accounts in a folder you choose, for example in Google Drive, so you can restore them on another Mac.")
        }
    }

    private var setUp: some View {
        Group {
            LabeledContent("Folder") {
                HStack(spacing: 8) {
                    if let folder {
                        Text(BackupController.displayName(of: folder))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                    }
                    Button(folder == nil ? "Choose…" : "Change…", action: chooseFolder)
                }
            }
            note("Pick a folder inside Google Drive, iCloud Drive or Dropbox to keep the copy in the cloud.")

            SecureField("Password", text: $password, prompt: Text("At least \(Backup.minimumPasswordLength) characters"))
            SecureField("Repeat password", text: $repeated, prompt: Text("The same again"))
            note("The copy is encrypted with this password and cannot be opened without it. A few unrelated words make a strong one. You will need it to restore, so keep it somewhere safe.")

            HStack(spacing: 8) {
                Text(error ?? missing ?? "")
                    .font(.callout)
                    .foregroundStyle(error == nil ? Color.secondary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Cancel", action: reset)
                Button("Turn On Backup") {
                    guard let folder else { return }
                    turnOn(folder, password) { problem in
                        if let problem { error = problem } else { reset() }
                    }
                }
                .disabled(missing != nil)
            }
        }
    }

    private func on(_ current: URL) -> some View {
        Group {
            LabeledContent {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([backup.fileURL ?? current])
                } label: {
                    Image(systemName: "folder")
                }
                .help("Show in Finder")
                .accessibilityLabel("Show in Finder")
            } label: {
                Text("Saving to")
                Text(BackupController.displayName(of: current))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(current.path)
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
            note("Saved again after every change. To restore, use Add Account → Open File… and the backup password.")
            HStack(spacing: 8) {
                Button("Turn Off") { backup.turnOff() }
                Spacer()
                Button("Back Up Now", action: backUpNow)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func reset() {
        settingUp = false
        folder = nil
        password = ""
        repeated = ""
        error = nil
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = folder ?? BackupController.cloudStorageFolder
        panel.prompt = "Choose"
        panel.message = "Choose where the encrypted backup is saved"
        if panel.runModal() == .OK, let url = panel.url { folder = url }
    }
}
