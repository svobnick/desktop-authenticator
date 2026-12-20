import AuthenticatorCore
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Shows the accounts as QR codes for a phone to scan: all at once as Google Authenticator transfer
/// codes, or one account per code as the otpauth:// link any authenticator reads.
struct ExportView: View {
    let accounts: [Account]
    let close: () -> Void

    enum Mode: String, CaseIterable, Identifiable {
        case batch = "All at once"
        case single = "One by one"
        var id: Self { self }
    }

    @State private var mode: Mode
    @State private var index = 0

    init(accounts: [Account], mode: Mode = .batch, close: @escaping () -> Void) {
        self.accounts = accounts
        self.close = close
        _mode = State(initialValue: mode)
    }

    private var batch: GoogleMigration.Export { GoogleMigration.export(accounts) }

    /// The codes to page through, each with the line under it.
    private var pages: [(link: String, caption: String)] {
        switch mode {
        case .batch:
            return batch.links.map { ($0, "") }
        case .single:
            return accounts.map {
                (OTPAuthLink.link(for: $0), $0.subtitle.isEmpty ? $0.title : "\($0.title) · \($0.subtitle)")
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: mode) { index = 0 }

            let pages = pages
            if pages.isEmpty {
                Text("No accounts to export")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                let page = pages[min(index, pages.count - 1)]
                if let image = Self.qrImage(page.link) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 280, height: 280)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                }
                if !page.caption.isEmpty {
                    Text(page.caption).font(.system(size: 13, weight: .medium)).lineLimit(1)
                }
                if pages.count > 1 {
                    HStack(spacing: 12) {
                        Button { index -= 1 } label: { Image(systemName: "chevron.left") }
                            .disabled(index == 0)
                            .keyboardShortcut(.leftArrow, modifiers: [])
                        Text("\(index + 1) of \(pages.count)")
                            .monospacedDigit()
                            .frame(minWidth: 72)
                        Button { index += 1 } label: { Image(systemName: "chevron.right") }
                            .disabled(index >= pages.count - 1)
                            .keyboardShortcut(.rightArrow, modifiers: [])
                    }
                }
            }

            note(mode == .batch
                 ? "For Google Authenticator and apps that read its transfer codes. In Google Authenticator: ⋮ → Transfer accounts → Import accounts → Scan QR code"
                 : "Any authenticator app reads these: add an account by scanning a QR code, once per account")
            if mode == .batch && !batch.leftOut.isEmpty {
                note("Not in these codes, Google Authenticator cannot hold them: "
                     + batch.leftOut.map(\.title).joined(separator: ", ")
                     + ". Move them one by one")
            }

            HStack {
                Spacer()
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func qrImage(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}
