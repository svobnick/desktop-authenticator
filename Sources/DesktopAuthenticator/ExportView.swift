import AuthenticatorCore
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Shows the accounts as Google Authenticator transfer QR codes, one after another, for the phone
/// to scan: Transfer accounts → Import accounts.
struct ExportView: View {
    let export: GoogleMigration.Export
    let close: () -> Void

    @State private var index = 0

    var body: some View {
        VStack(spacing: 16) {
            if export.links.isEmpty {
                Text("No accounts can move to Google Authenticator")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                if let image = Self.qrImage(export.links[index]) {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 280, height: 280)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                }
                if export.links.count > 1 {
                    HStack(spacing: 12) {
                        Button { index -= 1 } label: { Image(systemName: "chevron.left") }
                            .disabled(index == 0)
                        Text("Code \(index + 1) of \(export.links.count)")
                            .monospacedDigit()
                            .frame(minWidth: 96)
                        Button { index += 1 } label: { Image(systemName: "chevron.right") }
                            .disabled(index == export.links.count - 1)
                    }
                }
                Text("In Google Authenticator on the phone: ⋮ → Transfer accounts → Import accounts → Scan QR code")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !export.leftOut.isEmpty {
                Text("Left out, Google Authenticator cannot hold them: "
                     + export.leftOut.map { $0.title }.joined(separator: ", "))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Done", action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 360)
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
