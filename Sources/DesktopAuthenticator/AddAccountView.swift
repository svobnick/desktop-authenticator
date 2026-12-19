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
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Account").font(.title2.bold())

            VStack(alignment: .leading, spacing: 6) {
                Text("Paste an otpauth:// link, a Google Authenticator export link, or a setup key.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
        VStack(alignment: .leading, spacing: 8) {
            Text("Or read a QR code").foregroundStyle(.secondary)
            HStack {
                Button { toggleCamera() } label: {
                    Label(showsCamera ? "Stop Camera" : "Scan with Camera", systemImage: "camera")
                }
                Button { readQR(QRReader.stringsFromClipboard(), from: "the clipboard") } label: {
                    Label("From Clipboard", systemImage: "doc.on.clipboard")
                }
                Button(action: openImage) { Label("Open Image…", systemImage: "photo") }
            }
            if showsCamera { cameraView }
            Text("""
                To move accounts from Google Authenticator: on the phone open ⋮ → Transfer accounts → \
                Export accounts, then hold the QR code up to the camera. A long list is split into \
                several codes: show them one after another.
                """)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onDisappear { camera.stop() }
    }

    @ViewBuilder private var cameraView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(Color.black)
            switch camera.state {
            case .denied:
                Text("Camera access is off. Turn it on in System Settings → Privacy & Security → Camera.")
                    .foregroundStyle(.white).multilineTextAlignment(.center).padding()
            case .noCamera:
                Text("No camera found.").foregroundStyle(.white)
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

    private func readQR(_ texts: [String], from source: String) {
        guard !texts.isEmpty else {
            status = .failed("No QR code found in \(source).")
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
            status = .failed(lastError?.localizedDescription ?? "The QR code holds no account.")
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
