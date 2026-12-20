import AuthenticatorCore
import SwiftUI
import UniformTypeIdentifiers

/// Adds accounts from a pasted link, a setup key typed by hand, or a QR code read from the
/// camera, the clipboard or an image file.
struct AddAccountView: View {
    @ObservedObject var store: AccountStore
    let close: () -> Void

    @State private var text = ""
    @State private var issuer = ""
    @State private var name = ""
    @State private var status: Status?
    @StateObject private var camera = CameraScanner()
    @State private var showsCamera = false

    enum Status {
        case done(String)
        case failed(String)
    }

    private var isLink: Bool { text.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("otpauth") }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            section("From a QR code") {
                HStack(spacing: 8) {
                    Button { toggleCamera() } label: {
                        Label(showsCamera ? "Stop Camera" : "Scan with Camera", systemImage: "camera")
                    }
                    .buttonStyle(.borderedProminent)
                    Button("From Clipboard") { readQR(QRReader.stringsFromClipboard(), from: "the clipboard") }
                    Button("Open Image…", action: openImage)
                }
                .controlSize(.large)
                if showsCamera { cameraView }
                Text("From Google Authenticator: ⋮ → Transfer accounts → Export accounts, then show each code to the camera")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            section("From a link or setup key") {
                TextField("otpauth://… or JBSW Y3DP EHPK 3PXP", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit(addFromText)
                if !isLink && !text.isEmpty {
                    HStack(spacing: 8) {
                        TextField("Service, e.g. GitHub", text: $issuer)
                        TextField("Account, e.g. me@mail.com", text: $name)
                    }
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addFromText)
                }
            }

            Divider()

            section("From a backup") {
                HStack(spacing: 8) {
                    Button("Restore Backup…", action: restoreBackup)
                    Text("A .\(Backup.fileExtension) file and its password")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                if let status {
                    switch status {
                    case .done(let message):
                        Label(message, systemImage: "checkmark").foregroundStyle(.green)
                    case .failed(let message):
                        Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    }
                }
                Spacer()
                Button("Add", action: addFromText)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }
            .font(.callout)
        }
        .padding(20)
        .frame(width: 480)
        .onDisappear { camera.stop() }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .medium))
            content()
        }
    }

    @ViewBuilder private var cameraView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Color.black)
            switch camera.state {
            case .denied:
                Text("Camera access is off. Turn it on in System Settings → Privacy & Security → Camera.")
                    .foregroundStyle(.white).multilineTextAlignment(.center).padding()
            case .noCamera:
                Text("No camera found").foregroundStyle(.white)
            default:
                CameraPreview(session: camera.session)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .frame(width: 180, height: 180)
            }
        }
        .frame(height: 270)
    }

    private func toggleCamera() {
        if showsCamera {
            camera.stop()
            showsCamera = false
        } else {
            camera.onCode = { readQR([$0], from: "the camera") }
            camera.start()
            showsCamera = true
        }
    }

    private func openImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let found = panel.urls.compactMap(NSImage.init(contentsOf:)).flatMap(QRReader.strings(in:))
        readQR(found, from: panel.urls.count == 1 ? "the image" : "the images")
    }

    private func restoreBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: Backup.fileExtension) ?? .data]
        panel.directoryURL = BackupController.suggestedFolder().url
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = try? Data(contentsOf: url) else {
            status = .failed("The file could not be read")
            return
        }

        let alert = NSAlert()
        alert.messageText = "Password for \(url.lastPathComponent)"
        alert.informativeText = "The password set when backup was turned on"
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: "Restore")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        do {
            try add(ImportResult(accounts: try Backup.open(data, password: field.stringValue)))
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    private func readQR(_ texts: [String], from source: String) {
        guard !texts.isEmpty else {
            status = .failed("No QR code in \(source)")
            return
        }
        var merged = ImportResult(accounts: [])
        var lastError: Error?
        for text in texts {
            do {
                let result = try LinkImporter.read(text)
                merged.accounts += result.accounts
                merged.skipped += result.skipped
                merged.batchIndex = result.batchIndex
                merged.batchSize = result.batchSize
            } catch {
                lastError = error
            }
        }
        if merged.accounts.isEmpty && merged.skipped == 0 {
            status = .failed(lastError?.localizedDescription ?? "This QR code holds no account")
            return
        }
        do { try add(merged) } catch { status = .failed(error.localizedDescription) }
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
