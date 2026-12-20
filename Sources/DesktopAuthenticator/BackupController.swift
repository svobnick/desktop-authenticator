import AppKit
import AuthenticatorCore
import Foundation

/// Keeps an encrypted copy of the accounts in a folder, rewritten after every change. Pointed at
/// the Google Drive folder, Drive for desktop carries it to the cloud: no sign-in, no Google API.
@MainActor
final class BackupController: ObservableObject {
    static let fileName = "Desktop Authenticator.\(Backup.fileExtension)"

    /// Where the backup goes; nil while backup is off.
    @Published private(set) var folder: URL?
    @Published private(set) var lastBackup: Date?
    @Published private(set) var lastError: String?

    private let defaults = UserDefaults.standard
    private let password = KeychainStore(
        service: "com.svobnick.DesktopAuthenticator", account: "backup-password",
        label: "Desktop Authenticator backup password"
    )
    /// One write at a time, in order, so an older copy never lands over a newer one.
    private let queue = DispatchQueue(label: "backup")

    init() {
        folder = defaults.string(forKey: "backupFolder").map { URL(fileURLWithPath: $0, isDirectory: true) }
        lastBackup = defaults.object(forKey: "lastBackup") as? Date
    }

    var fileURL: URL? { folder?.appendingPathComponent(Self.fileName) }

    func turnOn(folder: URL, password text: String, accounts: [Account]) throws {
        try password.write(Data(text.utf8))
        self.folder = folder
        defaults.set(folder.path, forKey: "backupFolder")
        backUp(accounts)
    }

    /// The accounts of a backup already in `folder` (on a new Mac, or after turning backup off
    /// and on), so they are merged in before the first write instead of being written over.
    /// Nil when the folder has none; throws when it has one sealed with another password.
    static func existingAccounts(in folder: URL, password: String) throws -> [Account]? {
        let file = folder.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: file) else { return nil }
        do {
            return try Backup.open(data, password: password)
        } catch Backup.Failure.wrongPassword {
            throw NSError(domain: "Backup", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "This folder already has a backup with another password. Use that password or another folder"])
        }
    }

    func turnOff() {
        folder = nil
        lastError = nil
        defaults.removeObject(forKey: "backupFolder")
        try? password.delete()
    }

    func backUp(_ accounts: [Account]) {
        guard let folder, let fileURL else { return }
        // An empty list never replaces a backup that has accounts in it.
        if accounts.isEmpty && FileManager.default.fileExists(atPath: fileURL.path) { return }
        guard let stored = try? password.read() else {
            lastError = "The backup password is missing, turn backup off and on again"
            return
        }
        let text = String(decoding: stored, as: UTF8.self)
        queue.async {
            let outcome: Result<Void, Error> = Result {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Backup.seal(accounts, password: text).write(to: fileURL, options: .atomic)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    switch outcome {
                    case .success:
                        self.lastBackup = Date()
                        self.lastError = nil
                        self.defaults.set(self.lastBackup, forKey: "lastBackup")
                    case .failure(let error):
                        self.lastError = error.localizedDescription
                    }
                }
            }
        }
    }

    /// The Google Drive folder of Drive for desktop when there is one, else Documents.
    static func suggestedFolder() -> (url: URL, isGoogleDrive: Bool) {
        let files = FileManager.default
        let home = files.homeDirectoryForCurrentUser
        let cloud = home.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        let drives = ((try? files.contentsOfDirectory(at: cloud, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
            .sorted { $0.path < $1.path }
        if let drive = drives.first {
            let inside = ((try? files.contentsOfDirectory(at: drive, includingPropertiesForKeys: nil)) ?? [])
                .filter { !$0.lastPathComponent.hasPrefix(".") }
            // "My Drive" is localized ("Мой диск", "Meine Ablage" …); shared drives sit beside it.
            let myDrive = inside.first { ["My Drive", "Мой диск"].contains($0.lastPathComponent) }
                ?? inside.first { !$0.lastPathComponent.localizedCaseInsensitiveContains("shared") }
            return ((myDrive ?? drive).appendingPathComponent("Desktop Authenticator", isDirectory: true), true)
        }
        return (home.appendingPathComponent("Documents/Desktop Authenticator", isDirectory: true), false)
    }

    /// `~/Library/CloudStorage/GoogleDrive-…/My Drive/Desktop Authenticator` → `Google Drive › My Drive › Desktop Authenticator`.
    static func displayName(of folder: URL) -> String {
        let parts = folder.standardizedFileURL.pathComponents
        if let index = parts.firstIndex(where: { $0.hasPrefix("GoogleDrive-") }) {
            return (["Google Drive"] + parts[(index + 1)...]).joined(separator: " › ")
        }
        return (folder.path as NSString).abbreviatingWithTildeInPath
    }
}
